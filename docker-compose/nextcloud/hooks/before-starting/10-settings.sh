#!/bin/sh
# Runs as www-data on every container start (nextcloud image hook).
# Keep every command idempotent and never fail the start: a non-zero exit stops the container.
# On failure print only command/app/key: full args would put secrets into docker logs
occ() { php /var/www/html/occ "$@" || echo "hook: occ $1 $2 $3 failed (ignored)"; }

# A redeploy may restart db and nextcloud together (depends_on is only honoured on a fresh "up"):
# wait up to 3 min for the database, otherwise every occ call below fails
i=0
until php /var/www/html/occ app:list --enabled >/dev/null 2>&1; do
  i=$((i + 1))
  if [ "$i" -ge 90 ]; then echo "hook: database not reachable, skipping settings"; exit 0; fi
  sleep 2
done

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

# Talk: HPB (signaling), TURN/STUN (both served by the "talk" container) and the recording server.
# Plain sets of the whole value, so re-running is harmless. Secrets must be hex (they go into JSON).
if [ -n "${TALK_SIGNALING_SECRET:-}" ] && [ -n "${TALK_TURN_SECRET:-}" ] && [ -n "${TALK_RECORDING_SECRET:-}" ]; then
  occ config:app:set spreed signaling_servers --value="{\"servers\":[{\"server\":\"https://${NEXTCLOUD_DOMAIN}/standalone-signaling/\",\"verify\":true}],\"secret\":\"${TALK_SIGNALING_SECRET}\"}"
  # TURN/STUN: config:app:set --type=array needs an interactive "yes", so use talk's own commands (delete+add = idempotent)
  php /var/www/html/occ talk:turn:delete turn "${NEXTCLOUD_DOMAIN}:3478" udp,tcp >/dev/null 2>&1
  occ talk:turn:add turn "${NEXTCLOUD_DOMAIN}:3478" udp,tcp --secret="${TALK_TURN_SECRET}"
  # Talk refills an empty STUN list with stun.nextcloud.com:443, so add ours before removing the default
  php /var/www/html/occ talk:stun:delete "${NEXTCLOUD_DOMAIN}:3478" >/dev/null 2>&1
  occ talk:stun:add "${NEXTCLOUD_DOMAIN}:3478"
  php /var/www/html/occ talk:stun:delete stun.nextcloud.com:443 >/dev/null 2>&1 # default public STUN, ours is enough
  occ config:app:set spreed recording_servers --value="{\"servers\":[{\"server\":\"http://nextcloud-talk-recording:1234\",\"verify\":false}],\"secret\":\"${TALK_RECORDING_SECRET}\"}"
  occ config:app:set spreed call_recording_transcription --value=yes  # needs a speech-to-text provider (integration_openai)
  occ config:app:set spreed call_recording_summary --value=yes        # needs a summary provider (integration_openai)
fi

exit 0
