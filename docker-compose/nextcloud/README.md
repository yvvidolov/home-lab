> NOTE: Beware of coturn port forward range: even 500 ports take 10gb ram!!

### NextCloud

### Setup warnings (admin overview) — how they're handled

| Warning | Fix |
|---|---|
| Default phone region, Maintenance window, Missing indices | `hooks/before-starting/10-settings.sh` (every start) |
| Mimetype migrations | `hooks/post-upgrade/10-repair.sh` (after upgrades); first time run it by hand, see below |
| Client Push | `notify_push` service + NPM location, see below |
| MariaDB 12 | pinned `mariadb:12.0`; supported again as 12.3 LTS from Nextcloud 35, see below |
| Email | fill `SMTP_*` / `MAIL_*` in `.env` |
| HSTS | NPM -> Proxy host `cloud.vidolov.net` -> SSL -> enable **HSTS** (TLS terminates there) |
| Internet connectivity | diagnose, see below |
| AppAPI deploy daemon | not using Ex-Apps: `occ app:disable app_api` |
| Talk High-performance backend | optional, only for calls with 3+ people |
| Office | `eurooffice` service + app, see below |

Hook scripts must stay executable (`chmod +x hooks/*/*.sh`), the image skips non-executable ones.

#### One-time commands
```bash
occ() { docker exec -u www-data nextcloud php occ "$@"; }
occ maintenance:repair --include-expensive   # mimetype migrations, can take a while
occ db:add-missing-indices
occ log:tail 50                               # see what the "errors in the log" are
```

#### MariaDB version
Nextcloud 35 supports MariaDB 10.11 LTS - 12.3 LTS. Running 12.0 on Nextcloud 32-34 is unsupported but works.
Plan: upgrade Nextcloud one major at a time (`NEXTCLOUD_TAG=33-apache`, deploy, check, repeat up to 35), then `DB_TAG=12.3`.
`MARIADB_AUTO_UPGRADE=1` upgrades the data files on start. Upgrading in place is fine; **downgrading is not** (needs dump/restore).
Always take a dump first:
```bash
docker exec nextcloud-db mariadb-dump -u root -p"$DB_ROOT_PASSWORD" --single-transaction --routines \
  --databases nextcloud_database > /zpool/docker/nextcloud/nc-db-$(date +%F).sql
```

#### Client Push (notify_push)
1. NPM -> proxy host `cloud.vidolov.net` -> Custom locations -> `/push/` -> `http://192.168.2.2:8012/`
   (Advanced tab, if needed: `proxy_set_header Upgrade $http_upgrade; proxy_set_header Connection "Upgrade";`)
2. Once `nextcloud-push` is running: `docker exec -u www-data nextcloud php occ notify_push:setup https://cloud.vidolov.net/push`

#### Euro-Office ("Nextcloud Office": edit docx/xlsx/pptx in the browser)
Service `eurooffice` (single container, bundles postgres/redis/rabbitmq). `hooks/before-starting` installs the
`eurooffice` app and sets its URLs + JWT secret from `EUROOFFICE_*` env vars, so nothing is configured by hand.
- Browsers use `https://${EUROOFFICE_DOMAIN}`; Nextcloud and Euro-Office talk internally (`http://eurooffice`, `http://nextcloud`).
- NPM: new proxy host `office.vidolov.net` -> `http://192.168.2.2:8013`, **Websockets Support ON**, SSL cert, Force SSL.
  Advanced: `client_max_body_size 16g;`
- DNS: `office.vidolov.net` -> public IP (same as `cloud`).
- Only one office app may be enabled: `occ app:disable richdocuments` / `onlyoffice` if present.
- Check: `occ eurooffice:documentserver --check`, then open a .docx in Files.
- Upgrade: bump `EUROOFFICE_TAG` (releases: https://github.com/Euro-Office/DocumentServer/releases).

#### Internet connectivity
```bash
docker exec nextcloud curl -sSI https://www.nextcloud.com | head -1
docker exec nextcloud getent hosts www.nextcloud.com    # DNS (AdGuard blocking?)
```
If the server is intentionally offline: `occ config:system:set has_internet_connection --type=boolean --value=false`

Disable WebAuth: `occ config:system:set --type boolean --value false auth.webauthn.enabled`

### Theming
Install app `custom css` and modify Theming -> Custom CSS
```css
.guest-box {
	box-shadow: 0px 0px 10px black;
	background-color: rgba(200, 200, 200, 0.5);
}

.logo {
	visibility: hidden;
}

footer.guest-box {
	visibility: hidden;
}

.alternative-logins .button-vue:hover {
	background-color: rgb(59, 71, 81) !important;
  	color: white !important;
}

.alternative-logins .button-vue {
	background-color: rgb(59, 71, 81) !important;
  	color: rgb(255, 107, 50) !important;
}

```

### SingleSignOn

#### OpenID
- Admin -> Apps -> Social -> Social Login
- Admin -> Administration Settings -> Social Login
  - 

#### OpenID
- Admin -> Apps -> Social -> OpenID Connect user backend
- Admin -> Administration Settings -> OpenID Connect
  - Identifier: `Authentik`
  - Client ID: `[Copy from Authentic Provider]`
  - Client secret: `[Copy from Authentic Provider]`
  - Discovery endpoint: `https://authentik.vidolov.net/application/o/nextcloud/.well-known/openid-configuration`
  - Scope: `openid email profile`
  - User ID mapping: `preferred_username`
  - Use unique user id: `Uncheck`
  - Auto provision: ?

#### LDAP
- Admin -> Apps -> App Bundles -> LDAP user and group backend 
- Admin -> Administration Settings -> LDAP/AD integration
  - Server: `192.168.2.2` `389`
  - `cn=ldapservice,DC=ldap,DC=goauthentik,DC=io`
  - `[ldapservice user password from authentik]`
  - `DC=ldap,DC=goauthentik,DC=io`
  - Users -> LDAP Filter: `(&(|(objectclass=inetOrgPerson))(|(memberof=cn=nextcloud_users,ou=groups,dc=ldap,dc=goauthentik,dc=io)))`
  - Login Attributes -> LDAP Filter: `(&(&(|(objectclass=inetOrgPerson))(|(memberof=cn=nextcloud_users,ou=groups,dc=ldap,dc=goauthentik,dc=io)))(|(cn=%uid)(mail=%uid)))`
  - Expert -> Internal Username Attribute: `cn`
  - Expert -> UUID Attribute for Users: `uid` # extremely important! this fixes a bug!
  - [NOT NEEDED] Advanced -> Directory Settings -> User Display Name Field: `cn`

##### LDAP logout fix
When using LDAP, users will be logged out every 5 minutes with log message: 'Session token credentials are invalid'  
The fix can be found here: 'https://github.com/nextcloud/server/issues/11113'  
Edit `config.php`:
'auth.storeCryptedPassword' => false
