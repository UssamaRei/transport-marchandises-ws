#!/bin/bash
set -eu
exec 3<>/dev/tcp/127.0.0.1/${SERVER_PORT}
printf 'GET %s HTTP/1.1\r\nHost: localhost\r\nConnection: close\r\n\r\n' "${HEALTH_PATH}" >&3
IFS= read -r status <&3
# The protected business route responds only after the web application starts.
[[ "$status" == *" 401 "* ]]
