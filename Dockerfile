FROM ubuntu:22.04

ARG GODOT_VERSION=4.8-stable
ENV DEBIAN_FRONTEND=noninteractive
ENV PORT=8080
ENV MAP_INDEX=0

RUN apt-get update && apt-get install -y --no-install-recommends \
    ca-certificates \
    curl \
    unzip \
    libfontconfig1 \
    libxi6 \
    libxcursor1 \
    libxinerama1 \
    libxrandr2 \
    && rm -rf /var/lib/apt/lists/*

# Download official Godot 4 Linux x86_64 binary
RUN curl -fsSL "https://github.com/godotengine/godot/releases/download/${GODOT_VERSION}/Godot_v${GODOT_VERSION}_linux.x86_64.zip" -o /tmp/godot.zip \
    && unzip -q /tmp/godot.zip -d /tmp/godot \
    && mv /tmp/godot/Godot_v${GODOT_VERSION}_linux.x86_64 /usr/local/bin/godot \
    && chmod +x /usr/local/bin/godot \
    && rm -rf /tmp/godot.zip /tmp/godot

WORKDIR /app
COPY . /app

# Strip editor-only MCP addon references in the dedicated server container
RUN sed -i '/godot_mcp_toolkit/d' /app/project.godot

# Pre-import project resources into .godot/ cache for fast Render.com cold starts
RUN /usr/local/bin/godot --headless --path /app --import || true

EXPOSE 8080

# Render.com injects PORT automatically; NetworkManager reads OS.get_environment("PORT")
CMD ["sh", "-c", "/usr/local/bin/godot --headless --path /app -- --server"]
