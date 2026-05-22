#!/usr/bin/env bash
# =============================================================
# setup-folders.sh - Carpetas de grupo persistentes en Nextcloud
#
# Permisos:
#   contabilidad → Contabilidad/ (rw)
#   RRHH         → RRHH/         (rw)
#   tecnologia   → ambas         (ro)
# =============================================================
set -uo pipefail   # sin -e: gestionamos errores manualmente

COMPOSE_DIR="${1:-$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)}"
cd "$COMPOSE_DIR"

log()  { echo "[Nextcloud Folders] $*" >&2; }
warn() { echo "[Nextcloud Folders] WARN: $*" >&2; }
die()  { echo "[Nextcloud Folders] ERROR: $*" >&2; exit 1; }

occ() { docker compose exec -T -u www-data nextcloud php occ "$@"; }

# ---- 1. Esperar Nextcloud ----
log "Esperando Nextcloud listo..."
WAITED=0
until occ status 2>/dev/null | grep -q "installed: true"; do
    sleep 5; WAITED=$((WAITED + 5))
    [ "$WAITED" -lt 240 ] || die "Timeout esperando Nextcloud."
done

# ---- 2. Habilitar groupfolders ----
log "Habilitando app groupfolders..."
if occ app:enable groupfolders 2>&1; then
    log "  groupfolders habilitado."
else
    warn "app:enable fallo, intentando app:install..."
    occ app:install groupfolders 2>&1 \
        && occ app:enable groupfolders 2>&1 \
        || die "No se pudo instalar/habilitar groupfolders."
fi

# ---- 3. Crear grupos locales y asignar usuarios LDAP ----
# Los grupos LDAP no se cargan en oc_groups hasta el primer login.
# Creamos grupos locales con los mismos nombres para que groupfolders
# pueda asignarlos inmediatamente. Los usuarios LDAP (uid = NC username)
# ya existen porque configure-ldap.sh los registró.
log "Creando grupos locales en Nextcloud..."
for grp in contabilidad RRHH tecnologia; do
    occ group:add "$grp" 2>&1 || true   # ok si ya existe
done

log "Asignando usuarios a grupos locales..."
declare -A USER_GROUP=(
    [jperez]=contabilidad   [mlopez]=contabilidad  [cgomez]=contabilidad
    [amartinez]=RRHH        [lrodriguez]=RRHH       [esanchez]=RRHH
    [pramirez]=tecnologia
)
for uid in "${!USER_GROUP[@]}"; do
    grp="${USER_GROUP[$uid]}"
    log "  $uid → $grp"
    occ group:adduser "$grp" "$uid" 2>&1 || warn "  No se pudo agregar $uid a $grp"
done

log "Grupos en Nextcloud:"
occ group:list 2>&1 || true

# ---- 4. Limpiar Group Folders duplicados de runs anteriores ----
log "Limpiando Group Folders duplicados (si existen)..."
# Elimina todas las carpetas existentes para arrancar limpio en cada deploy
# Los archivos del volumen de datos persisten; solo se borran los metadatos
ALL_IDS=$(occ groupfolders:list --output=json 2>/dev/null \
    | python3 -c "
import sys, json
try:
    d = json.load(sys.stdin)
    ids = []
    if isinstance(d, list):
        ids = [str(f['id']) for f in d]
    elif isinstance(d, dict):
        ids = list(d.keys())
    print(' '.join(ids))
except: pass
" 2>/dev/null || true)

if [ -n "$ALL_IDS" ]; then
    log "  Eliminando Group Folders existentes: $ALL_IDS"
    for fid in $ALL_IDS; do
        occ groupfolders:delete "$fid" --force 2>&1 || warn "No se pudo eliminar folder $fid"
    done
fi

# ---- 5. Helpers ----

# Devuelve ID de group folder por nombre de mount point
# groupfolders v16 devuelve JSON array; versiones anteriores devuelven dict
get_folder_id() {
    local name="$1"
    occ groupfolders:list --output=json 2>/dev/null \
        | python3 -c "
import sys, json
try:
    d = json.load(sys.stdin)
    if isinstance(d, list):
        for f in d:
            if str(f.get('mount_point', '')) == sys.argv[1]:
                print(f['id']); sys.exit(0)
    elif isinstance(d, dict):
        for fid, f in d.items():
            if str(f.get('mount_point', '')) == sys.argv[1]:
                print(fid); sys.exit(0)
except Exception:
    pass
" "$name" 2>/dev/null || true
}

ensure_folder() {
    local name="$1" fid
    fid=$(get_folder_id "$name")
    if [ -z "$fid" ]; then
        log "Creando Group Folder: '$name'"
        local out
        out=$(occ groupfolders:create "$name" 2>&1)
        log "  occ output: $out"
        fid=$(echo "$out" | grep -oP '\d+' | tail -1)
        [ -n "$fid" ] || die "No se obtuvo ID para '$name'. Salida: $out"
        log "  -> ID $fid"
    else
        log "Group Folder '$name' ya existe (ID $fid)"
    fi
    echo "$fid"
}

assign_group() {
    local fid="$1" grp="$2"
    log "  Agregando grupo '$grp' a folder $fid..."
    occ groupfolders:group "$fid" "$grp" 2>&1 \
        || warn "  groupfolders:group fallo para '$grp' (puede ya existir)"
}

set_perms() {
    local fid="$1" grp="$2"; shift 2
    log "  Permisos de '$grp' en folder $fid: $*"
    occ groupfolders:permissions "$fid" "$grp" -- "$@" 2>&1 \
        || warn "  groupfolders:permissions fallo para '$grp'"
}

# ================================================================
# CONTABILIDAD
# ================================================================
CONT_ID=$(ensure_folder "Contabilidad")

assign_group "$CONT_ID" "contabilidad"
set_perms    "$CONT_ID" "contabilidad" read update create delete share

assign_group "$CONT_ID" "tecnologia"
set_perms    "$CONT_ID" "tecnologia"  read

log "Creando archivos en Contabilidad (ID $CONT_ID)..."
docker compose exec -T -e GF_ID="$CONT_ID" nextcloud bash << 'INNER'
BASE="/var/www/html/data/__groupfolders/${GF_ID}"
mkdir -p "$BASE"
echo "  Base path: $BASE"

if [ ! -f "$BASE/Presupuesto_Anual_2026.txt" ]; then
cat > "$BASE/Presupuesto_Anual_2026.txt" << 'EOF'
PRESUPUESTO ANUAL 2026
======================
Departamento : Contabilidad
Aprobado por : Gerencia General

Ingresos proyectados : $500,000
Gastos operativos    : $320,000
Utilidad esperada    : $180,000

Rubros principales:
  - Sueldos y salarios    $180,000
  - Alquiler y servicios   $60,000
  - Tecnologia e insumos   $45,000
  - Marketing               $35,000

Estado: BORRADOR - pendiente de aprobacion final
EOF
echo "  Creado: Presupuesto_Anual_2026.txt"
else
echo "  Ya existe: Presupuesto_Anual_2026.txt"
fi

if [ ! -f "$BASE/Balance_Mensual_Mayo2026.txt" ]; then
cat > "$BASE/Balance_Mensual_Mayo2026.txt" << 'EOF'
BALANCE MENSUAL - MAYO 2026
============================
Departamento : Contabilidad

ACTIVOS
  Caja y bancos            $42,000
  Cuentas por cobrar       $85,000
  Inventarios              $23,000
  Total activos corrientes $150,000

PASIVOS
  Cuentas por pagar        $48,000
  Obligaciones bancarias   $32,000
  Total pasivos corrientes  $80,000

PATRIMONIO NETO              $70,000

Responsable: Departamento de Contabilidad
Fecha cierre: 31/05/2026
EOF
echo "  Creado: Balance_Mensual_Mayo2026.txt"
else
echo "  Ya existe: Balance_Mensual_Mayo2026.txt"
fi

if [ ! -f "$BASE/Facturas_Pendientes.txt" ]; then
cat > "$BASE/Facturas_Pendientes.txt" << 'EOF'
FACTURAS PENDIENTES DE PAGO
============================
Departamento : Contabilidad

N    Proveedor            Monto     Vencimiento  Estado
---  -------------------  --------  -----------  -----------
001  Suministros S.A.     $12,500   2026-06-01   Por pagar
002  TechParts Ltda.       $8,300   2026-06-15   Por pagar
003  Servicios Nube         $4,750   2026-06-20   Por pagar

Total pendiente: $25,550

NOTA: Facturas con mas de 30 dias generan interes del 1.5%
EOF
echo "  Creado: Facturas_Pendientes.txt"
else
echo "  Ya existe: Facturas_Pendientes.txt"
fi

chown -R www-data:root "$BASE"
chmod -R 750 "$BASE"
ls -la "$BASE/"
INNER

# ================================================================
# RRHH
# ================================================================
RRHH_ID=$(ensure_folder "RRHH")

assign_group "$RRHH_ID" "RRHH"
set_perms    "$RRHH_ID" "RRHH"       read update create delete share

assign_group "$RRHH_ID" "tecnologia"
set_perms    "$RRHH_ID" "tecnologia" read

log "Creando archivos en RRHH (ID $RRHH_ID)..."
docker compose exec -T -e GF_ID="$RRHH_ID" nextcloud bash << 'INNER'
BASE="/var/www/html/data/__groupfolders/${GF_ID}"
mkdir -p "$BASE"
echo "  Base path: $BASE"

if [ ! -f "$BASE/Nominas_Mayo2026.txt" ]; then
cat > "$BASE/Nominas_Mayo2026.txt" << 'EOF'
NOMINAS MAYO 2026
==================
Departamento : Recursos Humanos

Usuario      Nombre           Depto.         Salario
-----------  ---------------  -------------  ----------
jperez       Juan Perez       Contabilidad   $3,200.00
mlopez       Maria Lopez      Contabilidad   $2,900.00
cgomez       Carlos Gomez     Contabilidad   $3,100.00
amartinez    Ana Martinez     RRHH           $3,400.00
lrodriguez   Luis Rodriguez   RRHH           $3,000.00
esanchez     Elena Sanchez    RRHH           $2,800.00
pramirez     Pedro Ramirez    Tecnologia     $4,200.00

Total nomina mensual: $22,600.00
Procesado por: Recursos Humanos
Fecha: 31/05/2026
EOF
echo "  Creado: Nominas_Mayo2026.txt"
else
echo "  Ya existe: Nominas_Mayo2026.txt"
fi

if [ ! -f "$BASE/Contratos_Vigentes.txt" ]; then
cat > "$BASE/Contratos_Vigentes.txt" << 'EOF'
CONTRATOS VIGENTES - 2026
==========================
Departamento : Recursos Humanos

Empleado         Tipo Contrato   Inicio       Vencimiento
---------------  --------------  -----------  -----------
Juan Perez       Indefinido      2022-03-01   N/A
Maria Lopez      Plazo Fijo      2024-01-15   2026-01-15 *RENOVAR*
Carlos Gomez     Indefinido      2021-07-01   N/A
Ana Martinez     Indefinido      2023-05-10   N/A
Luis Rodriguez   Plazo Fijo      2025-02-01   2027-02-01
Elena Sanchez    Indefinido      2022-11-20   N/A
Pedro Ramirez    Indefinido      2020-09-01   N/A

(*) Contratos proximos a vencer requieren accion inmediata.
EOF
echo "  Creado: Contratos_Vigentes.txt"
else
echo "  Ya existe: Contratos_Vigentes.txt"
fi

if [ ! -f "$BASE/Evaluaciones_Desempeno_2025.txt" ]; then
cat > "$BASE/Evaluaciones_Desempeno_2025.txt" << 'EOF'
EVALUACIONES DE DESEMPENO - CICLO 2025
========================================
Departamento : Recursos Humanos

Empleado         Puntaje   Resultado        Bono
---------------  --------  ---------------  ------
Juan Perez         87/100  Sobresaliente    5%
Maria Lopez        79/100  Bueno            3%
Carlos Gomez       91/100  Excelente        8%
Ana Martinez       85/100  Sobresaliente    5%
Luis Rodriguez     76/100  Bueno            3%
Elena Sanchez      88/100  Sobresaliente    5%
Pedro Ramirez      95/100  Excelente        10%

Escala: <70 Deficiente | 70-79 Bueno | 80-89 Sobresaliente | 90+ Excelente
Proxima evaluacion: Diciembre 2026
EOF
echo "  Creado: Evaluaciones_Desempeno_2025.txt"
else
echo "  Ya existe: Evaluaciones_Desempeno_2025.txt"
fi

chown -R www-data:root "$BASE"
chmod -R 750 "$BASE"
ls -la "$BASE/"
INNER

# ================================================================
# Escanear archivos + mostrar estado final
# ================================================================
log "Escaneando archivos en Nextcloud..."
occ files:scan --all 2>&1 || warn "files:scan fallo (no critico)"

log ""
log "Estado final de Group Folders:"
occ groupfolders:list 2>&1

log "================================================="
log "Setup completado."
log "  Contabilidad (ID $CONT_ID): contabilidad(rw) + tecnologia(ro)"
log "  RRHH         (ID $RRHH_ID): RRHH(rw)         + tecnologia(ro)"
log "================================================="
