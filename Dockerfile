FROM nginxinc/nginx-unprivileged:stable-alpine
USER 0RUN apk upgrade --no-cache
RUN apk del nginx-module-geoip nginx-module-image-filter nginx-module-njs nginx-module-xslt && apk upgrade --no-cache && apk add --no-cache --upgrade nginx
USER 101
COPY index.html preview.jpeg /usr/share/nginx/html/
EXPOSE 8080
