# ⚡ EV Grid Intelligence — Hosting Guide

## File Structure

Put all these files in **one folder**:

```
ev-grid/
├── ev_api.py                  ← Part E: FastAPI backend
├── ev_dashboard.py            ← Part D: Streamlit dashboard
├── requirements.txt           ← Python dependencies
├── Dockerfile.api             ← API container
├── Dockerfile.dashboard       ← Dashboard container
├── docker-compose.yml         ← Orchestration
├── nginx.conf                 ← Reverse proxy
└── deploy.sh                  ← One-command deploy
```

---

## Option 1 — Local / LAN (Quickest)

No Docker needed. Run the two services directly:

```bash
# Terminal 1 — API
pip install -r requirements.txt
uvicorn ev_api:app --host 0.0.0.0 --port 8000

# Terminal 2 — Dashboard
streamlit run ev_dashboard.py --server.port 8501 --server.address 0.0.0.0
```

Access on the same machine:
- Dashboard → http://localhost:8501
- API docs  → http://localhost:8000/docs

Access from other machines on your network:
- Replace `localhost` with your machine's local IP (e.g. `192.168.1.42`)

---

## Option 2 — Docker on Your Own Server (Recommended)

### Prerequisites
- A Linux server (Ubuntu 22.04 recommended) with at least **2 GB RAM, 2 vCPU**
- [Docker Engine](https://docs.docker.com/engine/install/ubuntu/) installed
- Port **80** and **443** open in your firewall / security group

### Deploy

```bash
# 1. Copy all files to the server
scp -r ev-grid/ user@your-server-ip:~/ev-grid
ssh user@your-server-ip
cd ~/ev-grid

# 2. Make deploy script executable
chmod +x deploy.sh

# 3. Deploy (builds images, starts services, generates SSL)
./deploy.sh
```

That's it. The script:
- Checks Docker is installed
- Generates a self-signed SSL cert (fine for internal/demo use)
- Builds both Docker images in parallel
- Starts API + Dashboard + Nginx
- Waits for health checks to pass
- Prints your URLs

### URLs after deploy
| Service | URL |
|---|---|
| Dashboard | `https://your-server-ip` |
| API (Swagger docs) | `https://your-server-ip/api/docs` |
| Health check | `https://your-server-ip/health` |

### Useful commands
```bash
./deploy.sh logs     # tail all container logs
./deploy.sh stop     # stop everything
./deploy.sh restart  # restart without rebuild
./deploy.sh status   # show container status
```

---

## Option 3 — Cloud VM (AWS / GCP / Azure)

### AWS EC2 (Free tier eligible: t3.small)

```bash
# 1. Launch Ubuntu 22.04 instance (t3.small or larger)
# 2. In Security Groups, open: port 22 (SSH), 80 (HTTP), 443 (HTTPS)

# 3. SSH in and install Docker
ssh -i your-key.pem ubuntu@ec2-xx-xx-xx-xx.compute.amazonaws.com

curl -fsSL https://get.docker.com | sh
sudo usermod -aG docker ubuntu
newgrp docker

# 4. Upload and deploy
scp -i your-key.pem -r ev-grid/ ubuntu@ec2-xx-xx-xx-xx.compute.amazonaws.com:~/
ssh -i your-key.pem ubuntu@ec2-xx-xx-xx-xx.compute.amazonaws.com
cd ev-grid && chmod +x deploy.sh && ./deploy.sh
```

**Estimated cost:** ~$15/month (t3.small on-demand), or free on t2.micro for light use.

### GCP Cloud Run (Serverless, pay-per-request)

```bash
# Build and push images to Google Artifact Registry
gcloud auth configure-docker
docker build -f Dockerfile.api -t gcr.io/YOUR_PROJECT/ev-api .
docker build -f Dockerfile.dashboard -t gcr.io/YOUR_PROJECT/ev-dashboard .
docker push gcr.io/YOUR_PROJECT/ev-api
docker push gcr.io/YOUR_PROJECT/ev-dashboard

# Deploy API
gcloud run deploy ev-api \
  --image gcr.io/YOUR_PROJECT/ev-api \
  --platform managed --region asia-south1 \
  --allow-unauthenticated --port 8000 --memory 1Gi

# Deploy Dashboard
gcloud run deploy ev-dashboard \
  --image gcr.io/YOUR_PROJECT/ev-dashboard \
  --platform managed --region asia-south1 \
  --allow-unauthenticated --port 8501 --memory 1Gi
```

**Note:** For Cloud Run, set `API_BASE_URL` env var in the dashboard service to point to the API Cloud Run URL.

---

## Option 4 — Free Hosting (Demo / Hackathon)

### Streamlit Community Cloud (Dashboard only, free)
1. Push `ev_dashboard.py` + `requirements.txt` to a **public GitHub repo**
2. Go to https://share.streamlit.io → Deploy → point to your repo
3. Done — gets a `*.streamlit.app` URL instantly

### Render.com (API + Dashboard, free tier)
1. Create account at https://render.com
2. New → Web Service → connect your GitHub repo
3. **API service:** Build command: `pip install -r requirements.txt` | Start: `uvicorn ev_api:app --host 0.0.0.0 --port $PORT`
4. **Dashboard service:** Start: `streamlit run ev_dashboard.py --server.port $PORT --server.address 0.0.0.0`
5. Both get free `*.onrender.com` URLs

---

## Production SSL (Let's Encrypt)

Once you have a real domain pointed at your server:

```bash
# Install certbot
sudo apt install certbot -y

# Stop nginx temporarily
./deploy.sh stop

# Get certificate
sudo certbot certonly --standalone -d yourdomain.com

# Copy certs to ssl/ folder
mkdir -p ssl
sudo cp /etc/letsencrypt/live/yourdomain.com/fullchain.pem ssl/
sudo cp /etc/letsencrypt/live/yourdomain.com/privkey.pem ssl/
sudo chown $USER:$USER ssl/*.pem

# Update nginx.conf — replace server_name _ with server_name yourdomain.com

# Redeploy
./deploy.sh deploy
```

Auto-renew (add to crontab):
```
0 3 * * * certbot renew --quiet && docker restart ev_nginx
```

---

## Environment Variables

| Variable | Default | Description |
|---|---|---|
| `API_BASE_URL` | `http://api:8000` | Dashboard → API URL (change for cloud deploy) |
| `PYTHONUNBUFFERED` | `1` | Stream logs immediately |

Set in `docker-compose.yml` under `environment:` or pass via `-e` flag.

---

## Troubleshooting

**Containers won't start:**
```bash
./deploy.sh logs     # check error messages
docker compose ps    # check status
```

**Port 80 already in use:**
```bash
sudo lsof -i :80     # find what's using it
# Edit docker-compose.yml → change "80:80" to "8080:80"
```

**Out of memory:**
- Upgrade to at least 2 GB RAM
- Or reduce `--workers 2` to `--workers 1` in `Dockerfile.api`

**Streamlit WebSocket disconnects:**
- Ensure Nginx `proxy_read_timeout` is set to a high value (already done in `nginx.conf`)
