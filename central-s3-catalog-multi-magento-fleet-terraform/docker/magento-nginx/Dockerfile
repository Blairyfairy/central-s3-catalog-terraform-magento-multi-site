FROM php:8.3-fpm-bookworm AS php
RUN apt-get update && apt-get install -y --no-install-recommends nginx curl unzip libicu-dev libzip-dev libpng-dev libjpeg-dev libfreetype6-dev default-mysql-client awscli \
 && docker-php-ext-configure gd --with-freetype --with-jpeg \
 && docker-php-ext-install bcmath gd intl opcache pdo_mysql sockets zip \
 && rm -rf /var/lib/apt/lists/*
WORKDIR /var/www/html
COPY --from=composer:2 /usr/bin/composer /usr/bin/composer
# COPY your Magento Open Source source tree after accepting its license requirements.
COPY nginx.conf /etc/nginx/nginx.conf
COPY entrypoint.sh /entrypoint.sh
RUN chmod +x /entrypoint.sh
EXPOSE 8080
ENTRYPOINT ["/entrypoint.sh"]
