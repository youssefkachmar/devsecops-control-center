
#!/bin/bash
set -euo pipefail

cd /var/www/glpi

# Azure deployment mode
if [ -n "${GLPI_DB_HOST:-}" ]; then

    : "${GLPI_DB_NAME:?Missing database name}"
    : "${GLPI_DB_USER:?Missing database user}"
    : "${GLPI_DB_PASSWORD:?Missing database password}"

    echo "[GLPI] Checking persistent directories"

    for directory in config files marketplace; do
        runuser -u www-data -- test -w "$directory"
    done

    if [ ! -f config/.dsoc-installed ]; then

        if [ -f config/config_db.php ]; then
            echo "[GLPI] Existing configuration detected. Manual verification required."
            exit 1
        fi

        echo "[GLPI] Initializing database with TLS"

        runuser -u www-data -- php bin/console database:install \
            --db-host="$GLPI_DB_HOST" \
            --db-port=3306 \
            --db-name="$GLPI_DB_NAME" \
            --db-user="$GLPI_DB_USER" \
            --db-password="$GLPI_DB_PASSWORD" \
            --db-ssl \
            --db-ssl-ca=/etc/ssl/certs/ca-certificates.crt \
            --no-interaction \
            --no-telemetry

        runuser -u www-data -- touch config/.dsoc-installed

        echo "[GLPI] Installation completed"

    else
        test -s config/config_db.php
        echo "[GLPI] Existing installation detected"
    fi
fi

echo "[GLPI] Starting Apache"

exec apache2-foreground
