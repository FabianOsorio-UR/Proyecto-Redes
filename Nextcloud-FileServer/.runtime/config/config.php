<?php
$CONFIG = array (
  'htaccess.RewriteBase' => '/',
  'memcache.local' => '\\OC\\Memcache\\APCu',
  'apps_paths' => 
  array (
    0 => 
    array (
      'path' => '/var/www/html/apps',
      'url' => '/apps',
      'writable' => false,
    ),
    1 => 
    array (
      'path' => '/var/www/html/custom_apps',
      'url' => '/custom_apps',
      'writable' => true,
    ),
  ),
  'overwriteprotocol' => 'https',
  'trusted_proxies' => 
  array (
    0 => 'nginx',
  ),
  'upgrade.disable-web' => true,
  'passwordsalt' => 'kltSWf4IQjv/PXjjOYzYnWzeEFiUt1',
  'secret' => '8Xb4E8iWG6qOC4PcwS41PRZARMiR/+Uz08RrJI1xQYxzo/4L',
  'trusted_domains' => 
  array (
    0 => 'localhost',
    1 => '192.168.100.30',
    2 => 'misarchivos.com',
    3 => 'www.misarchivos.com',
    4 => 'files.misarchivos.com',
  ),
  'datadirectory' => '/var/www/html/data',
  'dbtype' => 'mysql',
  'version' => '28.0.14.1',
  'overwrite.cli.url' => 'https://localhost',
  'dbname' => 'nextcloud',
  'dbhost' => 'db',
  'dbport' => '',
  'dbtableprefix' => 'oc_',
  'mysql.utf8mb4' => true,
  'dbuser' => 'nextcloud_user',
  'dbpassword' => '86WeSox1VNXVMVvvgmcLxDuqoU4lxNpJWDmTj6OlvM8=',
  'installed' => true,
  'instanceid' => 'ocxoy6l333nf',
  'ldapProviderFactory' => 'OCA\\User_LDAP\\LDAPProviderFactory',
);
