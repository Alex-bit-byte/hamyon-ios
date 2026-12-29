FROM nginx:stable-alpine
ARG SUPPORT_EMAIL
ARG PUBLISHER
COPY nginx.conf /etc/nginx/conf.d/default.conf
COPY public /usr/share/nginx/html
# Without the address and the name the pages are not valid for the stores: the build stops.
RUN test -n "$SUPPORT_EMAIL" && test -n "$PUBLISHER" \
 && sed -i "s|%%SUPPORT_EMAIL%%|$SUPPORT_EMAIL|g; s|%%PUBLISHER%%|$PUBLISHER|g" /usr/share/nginx/html/*.html \
 && ! grep -l '%%' /usr/share/nginx/html/*.html
EXPOSE 80
