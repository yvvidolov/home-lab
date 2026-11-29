#!/bin/sh
# Runs as www-data after an image upgrade (nextcloud image hook).
occ() { php /var/www/html/occ "$@" || echo "hook: occ $* failed (ignored)"; }

# "Mimetype migrations available" + other expensive repair steps skipped by the normal upgrade
occ maintenance:repair --include-expensive
occ db:add-missing-indices
occ db:add-missing-columns
occ db:add-missing-primary-keys

exit 0
