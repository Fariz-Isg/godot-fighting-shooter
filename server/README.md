# ULTRABLADE // Arena — Free Web (itch.io) + Render.com Deployment Guide

## 1. Deploy the Free WebSocket Dedicated Server (Render.com)

1. Push this project repository to GitHub (or GitLab).
2. Go to [render.com](https://render.com) → **New +** → **Blueprint** (auto-reads `render.yaml`) or **Web Service** (select Docker runtime + root `Dockerfile`, **Free** plan).
3. Optional environment variables:
   - `PORT`: automatically injected by Render (default `8080`).
   - `MAP_INDEX`: `0` = Industrial Foundry, `1` = Neon Cyber Rooftops, `2` = Retro Cyber Colosseum.
4. Once deployed, Render gives you a free HTTPS/WSS URL such as:
   `https://ultrablade-arena-server.onrender.com`
5. Players join by entering `wss://ultrablade-arena-server.onrender.com` (or simply `ultrablade-arena-server.onrender.com`) in the Lobby **SERVER URL** field!

> Note: Render's free tier spins down after 15 minutes of inactivity. The first player to connect wakes it up in ~20–40 seconds.

---

## 2. Export the Browser Build for itch.io (`build_web.zip`)

1. Install Godot 4.8 Export Templates once:
   - In the Godot Editor: **Editor → Manage Export Templates… → Download and Install**.
2. Run the export & zip script from the project root:
   ```bash
   chmod +x scripts/export_web.sh
   ./scripts/export_web.sh
   ```
   Or manually:
   ```bash
   /home/katana/Applications/Godot_v4.8-stable_linux.x86_64 --headless --path /home/katana/new-game-project --export-release "Web" /home/katana/new-game-project/build_web/index.html
   cd /home/katana/new-game-project/build_web && zip -r ../build_web.zip .
   ```
3. On **itch.io** → Create New Project:
   - **Kind of project:** `HTML`
   - Upload `build_web.zip` and check **"This file will be played in the browser"**.
   - **Embed options:** Viewport `1280 × 720`, enable **Fullscreen button**.
   - **SharedArrayBuffer:** Leave **OFF** (the export preset uses `variant/thread_support=false` single-threaded WebAssembly for maximum browser compatibility).

---

## 3. Local WebSocket Testing (2 Windows or Headless + Client)

Start a local headless dedicated server on port `8080`:
```bash
PORT=8080 MAP_INDEX=0 GODOT_MCP_RUNTIME=0 /home/katana/Applications/Godot_v4.8-stable_linux.x86_64 --headless --path /home/katana/new-game-project -- --server
```
Then run the game in Godot (`F5`), leave **SERVER URL** as `ws://127.0.0.1:8080`, and click **JOIN GAME**!
