
FROM php:8.4-apache-bookworm

ARG GLPI_VERSION=12.0.2

RUN apt-get update \
    && apt-get install -y --only-upgrade linux-libc-dev \
    && apt-get install -y --no-install-recommends \
    ca-certificates \
    curl \
    libicu-dev \
    libpng-dev \
    libjpeg62-turbo-dev \
    libfreetype6-dev \
    libzip-dev \
    libonig-dev \
    libcurl4-openssl-dev \
    libbz2-dev \
    zlib1g-dev \
    && rm -rf /var/lib/apt/lists/*

RUN docker-php-ext-configure gd \
        --with-freetype --with-jpeg \
    && docker-php-ext-install -j2 \
        bcmath \
        bz2 \
        curl \
        exif \
        gd \
        intl \
        mbstring \
        mysqli \
        opcache \
        zip

RUN cp "$PHP_INI_DIR/php.ini-production" \
       "$PHP_INI_DIR/php.ini" \
    && printf '%s\n' \
       'memory_limit=256M' \
       'upload_max_filesize=20M' \
       'post_max_size=25M' \
       'session.cookie_httponly=1' \
       'session.cookie_samesite=Lax' \
       > "$PHP_INI_DIR/conf.d/glpi.ini"

RUN curl -fSL --retry 3 \
    "https://github.com/glpi-project/glpi/releases/download/${GLPI_VERSION}/glpi-${GLPI_VERSION}.tgz" \
    -o /tmp/glpi.tgz \
    && tar -xzf /tmp/glpi.tgz -C /var/www/ \
    && rm /tmp/glpi.tgz \
    && test -f /var/www/glpi/public/index.php \
    && chown -R www-data:www-data /var/www/glpi

COPY apache-glpi.conf \
     /etc/apache2/sites-available/000-default.conf

RUN a2enmod rewrite headers

WORKDIR /var/www/glpi

EXPOSE 80

COPY entrypoint.sh /usr/local/bin/glpi-start

RUN sed -i 's/\r$//' /usr/local/bin/glpi-start \
    && chmod 755 /usr/local/bin/glpi-start

CMD ["/bin/bash", "/usr/local/bin/glpi-start"]