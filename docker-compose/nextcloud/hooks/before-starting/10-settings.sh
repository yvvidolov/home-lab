#!/bin/sh
# Runs as www-data on every container start (nextcloud image hook).
# Keep every command idempotent and never fail the start: a non-zero exit stops the container.
occ() { php /var/www/html/occ "$@" || echo "hook: occ $* failed (ignored)"; }

# "Default phone region"
occ config:system:set default_phone_region --value="${DEFAULT_PHONE_REGION:-BG}"

# "Maintenance window start" - hour in UTC (1 UTC = 03:00 Sofia); heavy jobs run in the 4h after it
occ config:system:set maintenance_window_start --type=integer --value="${MAINTENANCE_WINDOW_START:-1}"

# Let the notify_push container talk to Nextcloud over the internal network as http://nextcloud
occ config:system:set trusted_domains 10 --value=nextcloud

# "Database missing indices" - no-op when nothing is missing
occ db:add-missing-indices

# "Client Push" - install the app the notify_push container runs from
if ! php /var/www/html/occ app:list --enabled --output=json | grep -q '"notify_push"'; then
  occ app:install notify_push
fi

# Euro-Office ("Nextcloud Office"): install the app and point it at the document server
if [ -n "${EUROOFFICE_DOMAIN:-}" ] && [ -n "${EUROOFFICE_JWT_SECRET:-}" ]; then
  if ! php /var/www/html/occ app:list --enabled --output=json | grep -q '"eurooffice"'; then
    occ app:install eurooffice
  fi
  occ config:app:set eurooffice DocumentServerUrl --value="https://${EUROOFFICE_DOMAIN}/" # browsers
  occ config:app:set eurooffice DocumentServerInternalUrl --value="http://eurooffice/"  # nextcloud -> server
  occ config:app:set eurooffice StorageUrl --value="http://nextcloud/"                  # server -> nextcloud
  occ config:app:set eurooffice jwt_secret --value="${EUROOFFICE_JWT_SECRET}"
  occ config:app:set eurooffice jwt_header --value="Authorization"
fi

exit 0
