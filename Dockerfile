# check=skip=InvalidDefaultArgInFrom
ARG PHP_IMAGE

FROM ${PHP_IMAGE}

ARG PHP_EXTENSIONS="bcmath curl ffi igbinary intl mbstring msgpack opcache pcntl shmop sockets sysvmsg uuid uv xdebug zip zstd"
ARG SYSTEM_PACKAGES="ca-certificates curl lsb-release nghttp2 sudo unzip wget zip"

# export ENV variables
ENV \
  COMPOSER_HOME=/app/var/composer \
  COMPOSER_NO_INTERACTION=1 \
  COMPOSER_PROCESS_TIMEOUT=0 \
  PHP_INI_MEMORY_LIMIT=256M \
  PHP_INI_SCAN_DIR=":/app/etc/php/conf.d" \
  PHP_INI_TEMPLATE_FILE=production \
  TZ=UTC \
  XDEBUG_MODE=off

# add rootfs overlay
COPY --link rootfs /

# install additional software
ADD --link --chmod=0755 https://github.com/mlocati/install-php-extensions/releases/download/0.10.1/install-php-extensions /usr/local/sbin/install-php-extensions

# system setup
RUN set -eu; \
## ensure container scripts are executable
  chmod +x \
    /docker-entrypoint.sh \
    /init.sh \
    /usr/local/bin/install-packages \
    /usr/local/sbin/install-php-extensions; \
  chmod 0440 /etc/sudoers.d/app-init; \
## install system packages
  install-packages $SYSTEM_PACKAGES; \
## create app user
  useradd \
    --no-create-home \
    --shell /bin/bash \
    --uid 1000 \
    app; \
# php setup
## install baseline extensions, using upstream refs on PHP 8.6 for those without a compatible release yet
  options="--install-composer"; \
  extensions=""; \
  php_86=$(php -r 'echo PHP_VERSION_ID >= 80600 ? 1 : 0;'); \
  [ "$php_86" = 1 ] && options="$options --unsupported-extensions=force"; \
  for extension in $PHP_EXTENSIONS; do \
    if [ "$php_86" = 1 ]; then \
      case "$extension" in \
        igbinary) extension=gh:igbinary/igbinary@938c05d3eb953663b20f4bcc7ca5b4cafb249b52 ;; \
        msgpack) extension=gh:msgpack/msgpack-php@4a6890850a9065f9a211951df4fc39c5a4c498ab ;; \
        xdebug) extension=xdebug:^3.6@dev ;; \
      esac; \
    fi; \
    extensions="$extensions $extension"; \
  done; \
  install-php-extensions $options $extensions; \
## run composer self-update
  composer self-update; \
## move php.ini template files to /app/etc/php
  mv /usr/local/etc/php/php.ini-development /app/etc/php/php.ini-development; \
  mv /usr/local/etc/php/php.ini-production /app/etc/php/php.ini-production; \
## symlink /app/etc/php/php.ini (copied into the container or symlinked during init) back to its scan location
  ln -sf /app/etc/php/php.ini /usr/local/etc/php/php.ini; \
## set the default php.ini template
  ln -sf /app/etc/php/php.ini-production /app/etc/php/php.ini; \
## let app update application files and trusted certificates
  chown -R 1000:1000 /app /etc/ssl/certs /usr/local/share/ca-certificates; \
## create world-writable phpstorm coverage directory in the expected location
  mkdir -p /opt/phpstorm-coverage; \
  chmod a+rw /opt/phpstorm-coverage; \
# cleanup
  rm -rf \
    /tmp/* \
    /usr/local/bin/docker-php-entrypoint \
    /var/lib/apt/lists/* \
    /var/cache/* \
    /var/log/* \
    /var/tmp/*

WORKDIR /app/src

USER app

ENTRYPOINT ["/docker-entrypoint.sh"]
CMD ["php", "-a"]
