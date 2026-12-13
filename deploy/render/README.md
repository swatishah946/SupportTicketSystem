# Free deployment: Render + Neon

Runs the whole app for $0, no card needed:

| Piece | Where | Free limits that matter |
|---|---|---|
| nginx + Uvicorn (REST + WebSockets) + Celery worker and beat | One Render free web service (`Dockerfile.render`) | 512 MB RAM, sleeps after 15 min without traffic, ~1 min to wake |
| Redis (Celery queue, WebSocket fan-out, cache, rate limits) | Render free Key Value | 25 MB, not persisted (fine: nothing permanent lives in Redis) |
| PostgreSQL | Neon free plan | 1 GB, never expires (Render's free Postgres is deleted after 30 days) |

How it differs from `docker-compose.prod.yml`: the same code and nginx config, but nginx, Uvicorn and
Celery share one container (`deploy/render/start.sh`), with Celery in a single process (`--pool=solo -B`)
to fit 512 MB. Measured locally: about 415 MB in total.

## 1. Database (Neon)
1. Sign up at neon.com (GitHub login works) and create a project. Region: **AWS Asia Pacific (Singapore)**.
2. On the project dashboard click **Connect**, turn **Connection pooling off**, and copy the connection
   string. It looks like `postgresql://user:password@ep-xxx.ap-southeast-1.aws.neon.tech/neondb?sslmode=require`.
   Use the direct (non-pooled) string, because Django keeps connections open for 10 minutes.

## 2. App and Redis (Render)
1. Sign up at render.com with GitHub and allow it to read the `SupportTicketSystem` repo.
2. **New > Blueprint**, pick the repo, branch `main`. Render reads `render.yaml` and shows two
   resources: `nexusdesk` (web) and `nexusdesk-redis` (Key Value).
3. It asks for the values marked `sync: false`:
   - `DATABASE_URL`: the Neon string from step 1.
   - `DEMO_PASSWORD`: the password for the demo accounts you'll share.
   - `GEMINI_API_KEY`: optional (free key from aistudio.google.com). Empty means the rule-based fallback.
4. Click **Apply**. The first build takes about 5-10 minutes. On first boot the app runs migrations and
   loads demo data (`SEED_DEMO=True`; it skips seeding once tickets exist).
5. Your URL is `https://nexusdesk.onrender.com` (or `nexusdesk-xxxx.onrender.com` if the name is taken).
   HTTPS, `ALLOWED_HOSTS` and `CSRF_TRUSTED_ORIGINS` are set automatically from Render's hostname.

## 3. Google sign-in
Google Cloud Console > Google Auth Platform > Clients > your web client > **Authorized JavaScript
origins** > add your exact Render URL (`https://...onrender.com`, no trailing slash). Wait 5+ minutes.
If the app's Audience is still *Testing*, publish it (or add test users) so others can sign in.

## 4. Lock down the admin account
The seeded admin uses `DEMO_PASSWORD`, which you'll share. Render's free plan has no shell, so change it
from the site: log in as `admin@nexusdesk.dev`, open `/admin/`, go to Users > admin@nexusdesk.dev > change
password. Share only the agent and customer logins.

## 5. Optional: keep it awake
Free services sleep after 15 minutes, so the first visit after a break takes about a minute, and SLA
escalation only runs while awake. To keep it up, create a free job on cron-job.org that requests
`https://<your-url>/api/health/` every 10 minutes. One always-on service uses about 744 of the
750 free hours a month, so don't run a second free web service in the same Render workspace.

## Updating
Every push to `main` redeploys automatically (Render's auto-deploy).

## Troubleshooting
- **Build fails**: Render > nexusdesk > Logs. Paste the last lines.
- **"Bad Request (400)"**: the hostname isn't allowed. Check `RENDER_EXTERNAL_HOSTNAME` appears in the
  environment (Render sets it), or add your URL to `ALLOWED_HOSTS` manually.
- **Out of memory / restarts**: make sure `WEB_CONCURRENCY` isn't set above 1.
- **Google button errors**: the origin in Google Cloud doesn't exactly match the URL.
