# Jarvis — Installation & Deployment

Jarvis is a local AI assistant deployed on Edith using Docker, FastAPI, React, and Ollama.

## Architecture

```text
Client
  │
  ▼
Jarvis Frontend
  │
  ▼
FastAPI Backend
  │
  ├── Ollama
  │     └── Local AI Model
  │
  └── Edith / Homelab services

Requirements
- Ubuntu Server
- Docker
- Docker Compose
- External Docker network: homelab
- Ollama running on Edith
- A compatible Ollama model
1. Clone the Repository
Clone the Jarvis repository:
git clone https://github.com/AnayJoshi7/Jarvis-AI-Assistant.git
cd Jarvis-AI-Assistant

2. Create the Docker Network
Jarvis uses Edith's existing external Docker network:
docker network create \
  --driver bridge \
  --subnet 172.20.0.0/16 \
  homelab

If the network already exists, Docker will report that it already exists. Do not recreate it.
3. Ollama
Ollama runs directly on Edith rather than inside the Jarvis container.
Check Ollama:
ollama --version

Check installed models:
ollama list

Example model:
qwen2.5:3b

Check that Ollama is listening:
ss -lntp | grep 11434

Jarvis connects to Ollama through the Docker bridge gateway:
http://172.20.0.1:11434

4. Jarvis Docker Configuration
Jarvis uses Docker Compose.
The important configuration is:
services:
  jarvis:
    build: .
    container_name: jarvis
    restart: unless-stopped
    ports:
      - "8001:8000"
    environment:
      OLLAMA_HOST: http://172.20.0.1:11434
      OLLAMA_MODEL: qwen2.5:3b
    networks:
      - homelab

networks:
  homelab:
    external: true

5. Build and Start Jarvis
From the Jarvis repository:
docker compose build
docker compose up -d

Check the container:
docker ps

Check logs:
docker logs jarvis

Follow logs:
docker logs -f jarvis

6. Restart / Redeploy
After pulling new changes:
git pull
docker compose down
docker compose build
docker compose up -d

For a normal restart without rebuilding:
docker compose restart

7. Verify the Backend
Check that the container is running:
docker ps | grep jarvis

Check the exposed port:
ss -lntp | grep 8001

Jarvis is exposed on:
http://EDITH_IP:8001

8. Git Deployment Workflow
Development is performed on the development machine.
Recommended workflow:
Development Machine
        │
        ▼
     GitHub
        │
        ▼
      Edith
        │
        ▼
 docker compose

On the development machine:
git add .
git commit -m "Describe the change"
git push origin main

On Edith:
cd ~/homelab/Jarvis-AI-Assistant
git pull
docker compose build
docker compose up -d

Do not edit the application source directly on Edith unless troubleshooting requires it.
9. Useful Commands
Container status
docker ps

Jarvis logs
docker logs jarvis

Follow logs
docker logs -f jarvis

Enter container
docker exec -it jarvis bash

Restart
docker compose restart

Stop
docker compose down

Start
docker compose up -d

10. Troubleshooting
Container is not running
docker ps -a | grep jarvis
docker logs jarvis

Check Ollama connectivity
From Edith:
curl http://127.0.0.1:11434/api/tags

From the Jarvis container:
docker exec jarvis curl http://172.20.0.1:11434/api/tags

Check Docker network
docker network inspect homelab

Rebuild after code/configuration changes
docker compose down
docker compose build --no-cache
docker compose up -d

11. Important Notes
- Jarvis source code is stored in GitHub.
- Ollama models are stored locally on Edith and are not part of the Git repository.
- Docker images are built on Edith.
- Persistent application data should not be committed to Git.
- Secrets and .env files containing credentials must not be committed.
- The homelab Docker network is shared with other Edith services.
Repository
Jarvis:
https://github.com/AnayJoshi7/Jarvis-AI-Assistant
Edith infrastructure:
https://github.com/AnayJ/Edith-homelab
