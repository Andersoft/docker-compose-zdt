# Zero Downtime Deployment PoC (Docker Compose + Traefik)

This Proof of Concept demonstrates how to achieve a true **Zero Downtime (ZDT)** rolling deployment using standard Docker Compose (Standalone), Traefik, and PowerShell. 

By default, Docker Compose does not support sequential rolling updates (it restarts containers in parallel, causing downtime). This PoC solves that limitation by using a custom orchestration script to manage the container lifecycle, Traefik for dynamic routing, and Node.js for graceful connection draining.

## 🌟 Key Features
* **Zero Dropped Requests:** Users experience no 502/503 errors during deployments.
* **Health Check Gates:** New versions are not routed traffic until they pass Docker's native health checks.
* **Graceful Shutdown:** Old containers stop accepting new requests but wait for active connections to finish before dying.
* **Automated Rollback:** If the new version fails its health check, the deployment aborts and the old version remains untouched.

---

## 🏗️ Architecture

1. **Traefik (Reverse Proxy):** Listens to the Docker socket. It automatically discovers containers and routes traffic ONLY to containers marked as `healthy`.
2. **Node.js API:** A simple web server that includes a simulated "warm-up" period, a `/health` endpoint, and listens for `SIGTERM` signals to drain connections gracefully.
3. **PowerShell Script (`deploy.ps1`):** The orchestrator. It manages the delicate "handshake" of scaling up the new version, waiting for health, and surgically removing the old version.

---

## 🚀 Getting Started

### Prerequisites
* Docker & Docker Compose installed.
* PowerShell (Native on Windows, or `pwsh` on macOS/Linux).
* `curl` available in your terminal.

### 1. Initial Spin-Up
To launch the initial version of the application:
```powershell
# Ensure VERSION=1.0.0 is set in your docker-compose.yml or .env
docker compose up -d --build
```

# 2. Start the Monitoring Loop
Open a second terminal window and run this loop to simulate continuous user traffic. The --max-time 2 ensures the loop doesn't freeze if a connection drops.

```powershell
while ($true) { 
    curl.exe -s http://localhost
    Start-Sleep -Milliseconds 500 
}
```

# 🔄 How to Perform a Zero Downtime Update
When you are ready to deploy a new version of the code:

1. Update the Version: Change the `VERSION` environment variable in `docker-compose.yml` (e.g., to 2.0.0).
2. Run the Deploy Script: `.\deploy.ps1 -ServiceName api`
3. Watch the Magic: Look at your monitoring loop terminal. You will see it seamlessly transition from Version 1.0.0 to Version 2.0.0 without a single failure or 404.

# 🧠 How the Deployment Script Works
The deploy.ps1 script bypasses Docker Compose's default parallel-update behavior by following a strict 4-step sequence:
1. Isolate: Captures the exact Container ID of the currently running (old) version.
2. Expand: Runs docker compose up --scale api=2 --no-recreate. This forces Docker to create the new version alongside the old one, rather than replacing it.
3. Wait: Enters a loop, polling docker inspect until the new container's status becomes healthy. (Traefik continues routing 100% of traffic to the old container during this time).
4. Swap & Shrink: Once healthy, the script explicitly runs docker stop on the old Container ID. Traefik detects this and shifts all traffic to the new container. Finally, it scales the service back down to 1.

# 🛑 Graceful Shutdown Details
To prevent actively downloading/processing users from being disconnected during Step 4, the Node.js application is configured to handle the SIGTERM signal sent by docker stop.

When the signal is received, the app:
1. Waits 2 seconds (giving Traefik time to update its routing table).
2. Calls server.close(), refusing new requests.
3. Keeps the process alive until all active requests resolve.
4. Exits cleanly with process.exit(0).

Note: Ensure your docker-compose.yml includes a stop_grace_period (e.g., 30s) that is longer than your longest expected API request, otherwise Docker will forcefully kill the container before it finishes draining.