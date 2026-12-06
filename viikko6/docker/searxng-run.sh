#!/usr/bin/env bash
# Week 6: start SearXNG in Docker on server A (nuuttilinux).
# Run with sudo. The container listens only on 127.0.0.1:8080;
# Nginx forwards http://195.148.20.88/salainenhakukone/ to it.
set -euo pipefail

mkdir -p /srv/searxng/config /srv/searxng/data

docker pull searxng/searxng:latest

docker run -d --name searxng --restart unless-stopped \
  -p 127.0.0.1:8080:8080 \
  -e SEARXNG_BASE_URL=http://195.148.20.88/salainenhakukone/ \
  -v /srv/searxng/config:/etc/searxng \
  -v /srv/searxng/data:/var/cache/searxng \
  searxng/searxng:latest
