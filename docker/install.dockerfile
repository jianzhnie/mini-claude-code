# Claude Code Dockerfile
# Docs: https://code.claude.com/docs/en/quickstart
# Setup: https://code.claude.com/docs/en/setup

FROM debian:bookworm-slim

# System deps: git is required by Claude Code for git operations
RUN apt-get update && \
    apt-get install -y --no-install-recommends git curl ca-certificates && \
    rm -rf /var/lib/apt/lists/*

# Install Claude Code via native install script (recommended method)
# Ref: https://code.claude.com/docs/en/setup#install-claude-code
RUN curl -fsSL https://claude.ai/install.sh | bash

# Non-root user for safer execution
RUN useradd -m -u 1001 claude

WORKDIR /workspace
USER claude

ENTRYPOINT ["claude"]
