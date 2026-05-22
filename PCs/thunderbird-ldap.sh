#!/bin/bash
set -e

REAL_THUNDERBIRD="/usr/bin/thunderbird"
MAIL_DOMAIN="empresa.local"
IMAP_HOST="192.168.100.40"
SMTP_HOST="172.16.50.30"
LOGIN_USER="$(id -un)"
LOGIN_UID="$(id -u)"

escape_pref() {
    printf '%s' "$1" | sed 's/\\/\\\\/g; s/"/\\"/g'
}

configure_ldap_profile() {
    local base_dir active_profile profile_dir full_name email

    # Lab LDAP accounts use uidNumber 2001-2007. Root and local utility
    # accounts must not receive mailboxes that do not exist on LDAP.
    if [ "$LOGIN_UID" -lt 2000 ]; then
        return
    fi

    base_dir="${HOME:-/home/$LOGIN_USER}/.thunderbird"
    mkdir -p "$base_dir"

    if [ -f "$base_dir/profiles.ini" ]; then
        active_profile="$(awk '
            /^\[Install/ {in_install=1; next}
            /^\[/ && in_install {in_install=0}
            in_install && /^Default=/ {print substr($0,9)}
        ' "$base_dir/profiles.ini" | tail -n 1)"

        if [ -z "$active_profile" ]; then
            active_profile="$(awk '
                /^\[Profile/ {in_profile=1; path=""; def=""; next}
                /^\[/ && in_profile {
                    if (def=="1" && path!="") print path
                    in_profile=0
                }
                in_profile && /^Path=/ {path=substr($0,6)}
                in_profile && /^Default=1/ {def="1"}
                END {if (in_profile && def=="1" && path!="") print path}
            ' "$base_dir/profiles.ini" | tail -n 1)"
        fi
    fi

    active_profile="${active_profile:-default-release}"
    profile_dir="$base_dir/$active_profile"
    mkdir -p "$profile_dir"

    cat > "$base_dir/profiles.ini" <<EOF
[Profile0]
Name=default-release
IsRelative=1
Path=$active_profile
Default=1

[General]
StartWithLastProfile=1
Version=2

[InstallFDC34C9F024745EB]
Default=$active_profile
Locked=1
EOF

    full_name="$(getent passwd "$LOGIN_USER" | cut -d: -f5 | cut -d, -f1)"
    full_name="$(escape_pref "${full_name:-$LOGIN_USER}")"
    email="$(escape_pref "$LOGIN_USER@$MAIL_DOMAIN")"

    cat > "$profile_dir/user.js" <<EOF
user_pref("mail.account.account1.identities", "id1");
user_pref("mail.account.account1.server", "server1");
user_pref("mail.account.account2.server", "server2");
user_pref("mail.accountmanager.accounts", "account1,account2");
user_pref("mail.accountmanager.defaultaccount", "account1");
user_pref("mail.accountmanager.localfoldersserver", "server2");

user_pref("mail.identity.id1.fullName", "$full_name");
user_pref("mail.identity.id1.useremail", "$email");
user_pref("mail.identity.id1.smtpServer", "smtp1");

user_pref("mail.server.server1.hostname", "$IMAP_HOST");
user_pref("mail.server.server1.name", "$email");
user_pref("mail.server.server1.port", 143);
user_pref("mail.server.server1.socketType", 2);
user_pref("mail.server.server1.type", "imap");
user_pref("mail.server.server1.userName", "$LOGIN_USER");
user_pref("mail.server.server1.login_at_startup", true);
user_pref("mail.server.server1.check_new_mail", true);
user_pref("mail.server.server1.check_time", 1);

user_pref("mail.server.server2.hostname", "Local Folders");
user_pref("mail.server.server2.name", "Local Folders");
user_pref("mail.server.server2.type", "none");
user_pref("mail.server.server2.userName", "nobody");

user_pref("mail.smtp.defaultserver", "smtp1");
user_pref("mail.smtpserver.smtp1.authMethod", 3);
user_pref("mail.smtpserver.smtp1.description", "Relay SMTP empresa.local");
user_pref("mail.smtpserver.smtp1.hostname", "$SMTP_HOST");
user_pref("mail.smtpserver.smtp1.port", 587);
user_pref("mail.smtpserver.smtp1.try_ssl", 2);
user_pref("mail.smtpserver.smtp1.username", "$LOGIN_USER");
user_pref("mail.smtpservers", "smtp1");

user_pref("mail.startup.enabledMailCheckOnce", true);
user_pref("mailnews.start_page.enabled", false);
user_pref("app.update.enabled", false);
EOF

}

configure_ldap_profile
exec "$REAL_THUNDERBIRD" "$@"
