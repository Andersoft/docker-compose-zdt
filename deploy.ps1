param(
    [Parameter(Mandatory=$true)]
    [string]$ServiceName
)

# 1. Get the exact ID of the OLD container currently running
$oldContainerId = docker compose ps -q $ServiceName

if (-not $oldContainerId) {
    Write-Host "No existing containers found. Starting normally..."
    docker compose up -d --wait $ServiceName
    exit 0
}

Write-Host "🚀 Starting Zero-Downtime Rollout for $ServiceName..." -ForegroundColor Cyan

# 2. THE FIX: Scale up WITH --no-recreate
# This explicitly tells Docker: "Do NOT kill the old container, even though the YAML changed."
# It creates a second instance using your new Version 9 code.
Write-Host "Creating new instance alongside the old one..." -ForegroundColor Yellow
docker compose up -d --scale "$ServiceName=2" --no-recreate

# 3. Identify the NEW container ID
$allIds = docker compose ps -q $ServiceName
$newContainerId = $allIds | Where-Object { $_ -notin $oldContainerId }

# 4. Wait for the NEW container to be healthy
Write-Host "Waiting for new instance to warm up..." -ForegroundColor Yellow
while ($true) {
    # Check if Docker marks the new container as 'healthy'
    $status = docker inspect --format='{{if .State.Health}}{{.State.Health.Status}}{{else}}{{.State.Status}}{{end}}' $newContainerId
    
    if ($status -eq "healthy" -or $status -eq "running") {
        Write-Host "`n✅ New version is healthy!" -ForegroundColor Green
        break
    }
    
    if ($status -eq "exited" -or $status -eq "unhealthy") {
        Write-Host "`n❌ New version failed to start. Rolling back..." -ForegroundColor Red
        docker stop $newContainerId | Out-Null
        docker rm $newContainerId | Out-Null
        docker compose up -d --scale "$ServiceName=1" --no-recreate
        exit 1
    }
    
    Write-Host "." -NoNewline
    Start-Sleep -Seconds 2
}



# 5. The Handover
Write-Host "Swapping traffic. Removing old instance..." -ForegroundColor Gray
# Because we explicitly stop and remove the old ID, Traefik seamlessly pushes all traffic to the new one.
docker stop $oldContainerId | Out-Null
docker rm $oldContainerId | Out-Null

# 6. Clean up Compose State
# We tell Compose we only want 1 instance running again. Since the old one is gone, it keeps the new one.
docker compose up -d --scale "$ServiceName=1" --no-recreate

Write-Host "🎉 Rollout Complete! Zero downtime achieved." -ForegroundColor Cyan