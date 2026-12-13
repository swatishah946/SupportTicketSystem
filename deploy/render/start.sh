#!/bin/bash
# Starts nginx, Uvicorn and Celery (worker with embedded beat) in one container.
# If any of them exits, the container exits and the host restarts it.
set -e
cd /app

python manage.py migrate --noinput

# First boot on an empty database: load demo accounts and tickets.
if [ "${SEED_DEMO:-False}" = "True" ]; then
  if ! python manage.py shell -c "import sys; from tickets.models import Ticket; sys.exit(0 if Ticket.objects.exists() else 1)"; then
    python manage.py seed_demo --tickets "${SEED_TICKETS:-120}" --force
  fi
fi

sed "s/__PORT__/${PORT:-10000}/" /etc/nginx/nexus.conf.template > /etc/nginx/conf.d/default.conf

uvicorn ticket_system.asgi:application --host 127.0.0.1 --port 8000 \
  --workers "${WEB_CONCURRENCY:-1}" --proxy-headers --forwarded-allow-ips='*' &

# --pool=solo keeps Celery to one process to fit 512 MB; -B runs the escalation schedule in it.
celery -A ticket_system worker -B --pool=solo --loglevel=INFO \
  --schedule /tmp/celerybeat-schedule &

nginx -g 'daemon off;' &

wait -n
exit $?
