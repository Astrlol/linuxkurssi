# Week 6: Docker, DNS and HTTPS

Server A (`nuuttilinux`, 195.148.20.88). Everything from weeks 1–5 keeps running.

| Address | What |
|---|---|
| http://195.148.20.88/viikko6/ | Week 6 page with the Docker screenshot |
| http://195.148.20.88/salainenhakukone | SearXNG in a Docker container (task A) |
| https://srv050.dyn.oulu.net | Virtual host 1, HTTPS with the wildcard certificate (task B) |
| http://srv050.dyn.oulu.net | The same site without HTTPS |
| http://fip-195-148-20-88.kaj.poutavm.fi | Virtual host 2, different page and document root |

```
                                  ┌─ /viikko1–6, /salainenhakukone ──> 127.0.0.1:8080 (SearXNG container)
Browser ──> Nginx :80 / :443 ─────┼─ srv050.dyn.oulu.net ────────────> /var/www/srv050.dyn.oulu.net
                                  └─ fip-195-148-20-88.kaj.poutavm.fi ─> /var/www/fip-195-148-20-88.kaj.poutavm.fi
```

## Files

| File | Installed as |
|---|---|
| `docker/searxng-run.sh` | The `docker run` command used to start the container |
| `nginx/salainenhakukone.conf` | `/etc/nginx/snippets/salainenhakukone.conf` |
| `nginx/srv050.dyn.oulu.net` | `/etc/nginx/sites-available/srv050.dyn.oulu.net` |
| `nginx/fip-195-148-20-88.kaj.poutavm.fi` | `/etc/nginx/sites-available/fip-195-148-20-88.kaj.poutavm.fi` |
| `sivut/viikko6/index.html` | `/var/www/html/viikko6/index.html` |
| `sivut/srv050/index.html` | `/var/www/srv050.dyn.oulu.net/index.html` |
| `sivut/fip/index.html` | `/var/www/fip-195-148-20-88.kaj.poutavm.fi/index.html` |
| `kuvat/docker-ps-stats.png` | Also copied to `/var/www/html/viikko6/` |

Not in the repository: the certificate's `.key` file, the dyndns password and SearXNG's `settings.yml` (it contains `secret_key`).

---

## Task A: Docker and SearXNG

### Installing Docker

```bash
sudo apt install docker.io
systemctl status docker      # active (running), enabled
sudo docker run --rm hello-world
```

I used Ubuntu's own `docker.io` package (Docker 29.1.3). Docker's own repository (`docker-ce`) would give a newer version and the `get.docker.com` script would be quicker, but the Ubuntu package gets security updates through unattended-upgrades like the rest of the system.

I did not add `ubuntu` to the `docker` group. Membership in that group is effectively root, because a container can mount any directory of the host. Every Docker command is run with `sudo` instead.

### Starting the container

```bash
sudo docker pull searxng/searxng:latest
sudo mkdir -p /srv/searxng/config /srv/searxng/data
sudo docker run -d --name searxng --restart unless-stopped \
  -p 127.0.0.1:8080:8080 \
  -e SEARXNG_BASE_URL=http://195.148.20.88/salainenhakukone/ \
  -v /srv/searxng/config:/etc/searxng \
  -v /srv/searxng/data:/var/cache/searxng \
  searxng/searxng:latest
```

| Option | Why |
|---|---|
| `-d` | Runs in the background |
| `--restart unless-stopped` | Docker starts the container again after a crash or a reboot |
| `-p 127.0.0.1:8080:8080` | docker-proxy forwards the host's port 8080 to the container. Only on 127.0.0.1, because Docker's published ports bypass the host firewall. The container is reachable from outside only through Nginx. |
| `-e SEARXNG_BASE_URL=...` | SearXNG builds its links, CSS paths and search URLs under `/salainenhakukone/` |
| `-v` | Configuration and cache stay on the host when the container is recreated |

Port 8080 was checked to be free before starting (`sudo ss -ltnp | grep -E ':8080|:443'`).

On the first start the container created `settings.yml` from its template and replaced the default `secret_key` (`grep -c ultrasecretkey` returns 0).

### docker ps and docker stats

![docker ps and docker stats](kuvat/docker-ps-stats.png)

- `docker ps`: the container `searxng` from `searxng/searxng:latest` is `Up`, port `127.0.0.1:8080->8080/tcp`.
- `docker stats`: 0.15 % CPU, 90 MiB of memory. The limit 7.56 GiB is the whole server, because no memory limit was set for the container.

The log shows errors for a few engines. `ahmia` and `torch` search the Tor network, which is not used. Wikipedia, Wikidata and OpenStreetMap require a contact URL (`SEARXNG_CONTACT_URL`), so they are off. The other engines work.

### Reverse proxy: /salainenhakukone

The location blocks are in their own snippet, and the existing default site got one line inside its `server { }` block (backup first in `~/default.ennen-viikko6`):

```nginx
    # Viikko 6: SearXNG-kontti
    include snippets/salainenhakukone.conf;
```

`proxy_pass http://127.0.0.1:8080;` has **no slash** after the port. Weeks 2 and 5 had a slash, which strips the prefix before the request reaches the app. Here the path goes to the container unchanged (`/salainenhakukone/search`), because SearXNG knows its prefix from `SEARXNG_BASE_URL`.

```bash
sudo nginx -t && sudo systemctl reload nginx
curl -sI http://127.0.0.1/salainenhakukone  | head -1   # 301 Moved Permanently
curl -sI http://127.0.0.1/salainenhakukone/ | head -1   # 200 OK
```

---

## Task B: DNS name, HTTPS and two virtual hosts

### DNS: srv050.dyn.oulu.net

I reserved `srv050` in the course list and set its address with Hurricane Electric's dynamic DNS. The password was read into a variable with `read -s`, so it is not shown on the screen and does not go to the shell history:

```bash
read -rs DYNSALASANA
curl "https://dyn.dns.he.net/nic/update" -d "hostname=srv050.dyn.oulu.net" -d "password=$DYNSALASANA" -d "myip=195.148.20.88"
unset DYNSALASANA
```

POST (`-d`) keeps the password out of the URL, so it does not end up in web server logs.

Check against Hurricane Electric's own name server:

```
$ host srv050.dyn.oulu.net ns1.he.net
srv050.dyn.oulu.net has address 195.148.20.88
```

### Certificate

The wildcard certificate package contains `dyn.oulu.net.pem` and `dyn.oulu.net.key`. I listed it before extracting (`tar -tzvf`) and checked it:

| Check | Result |
|---|---|
| Subject and SAN | `CN=*.dyn.oulu.net`, `DNS:*.dyn.oulu.net` |
| Issuer | Let's Encrypt `YE2` |
| Valid | 25 Nov 2026 – 23 Feb 2027 |
| Certificates in the `.pem` | 4 (certificate + intermediates, so browsers can build the chain) |
| Key matches certificate | Same SHA-256 of the public key from both: `openssl x509 -pubkey` and `openssl pkey -pubout` |

In the package the key had mode `-rwxr-xr-x` (readable by everyone). It was installed with tight permissions instead, and the extracted copy was deleted:

```bash
sudo install -o root -g root -m 644 certs/dyn.oulu.net.pem /etc/ssl/certs/dyn.oulu.net.pem
sudo install -o root -g root -m 600 certs/dyn.oulu.net.key /etc/ssl/private/dyn.oulu.net.key
```

The Nginx master process runs as root and reads the key before it starts the workers, so `600 root` is enough.

**Firewall:** cPouta security group `default`, new ingress rule TCP 443 from `0.0.0.0/0`.

### Two virtual hosts

Nginx picks the `server` block whose `server_name` matches the `Host` header. Requests for any other name, including the bare IP, still go to the old `default_server`, so weeks 1–6 and `/salainenhakukone` work as before.

| Name | Ports | Document root |
|---|---|---|
| `srv050.dyn.oulu.net` | 80 and 443 | `/var/www/srv050.dyn.oulu.net` |
| `fip-195-148-20-88.kaj.poutavm.fi` | 80 | `/var/www/fip-195-148-20-88.kaj.poutavm.fi` |

`srv050` serves the same page over HTTP and HTTPS, because the task asks for both. In production I would redirect HTTP to HTTPS with `return 301 https://$host$request_uri;`. The `fip-` name has no HTTPS, because the wildcard certificate only covers `*.dyn.oulu.net`.

```bash
sudo ln -s /etc/nginx/sites-available/srv050.dyn.oulu.net /etc/nginx/sites-enabled/
sudo ln -s /etc/nginx/sites-available/fip-195-148-20-88.kaj.poutavm.fi /etc/nginx/sites-enabled/
sudo nginx -t && sudo systemctl reload nginx
```

---

## Tests

| Test | Result |
|---|---|
| `docker ps` / `docker stats` show the running container | PASS, screenshot above |
| `http://195.148.20.88/salainenhakukone` searches through the container | PASS, `301` without and `200` with the slash, searches work in the browser |
| Port 8080 not reachable from outside | PASS, bound to `127.0.0.1` only |
| `http://srv050.dyn.oulu.net` | PASS, srv050 page |
| `https://srv050.dyn.oulu.net` | PASS, srv050 page, lock in the browser, no warning |
| `http://fip-195-148-20-88.kaj.poutavm.fi` | PASS, different page |
| Earlier weeks after the changes | PASS, `/viikko5/` returned `200` |
| After a reboot the container and all sites come back | PASS, /salainenhakukone/ answered 200 OK and all other sites came up as active. |

## Problems and lessons

- **`grep ':8080|:443'` proved nothing.** Without `-E`, `|` is a normal character, so an empty result did not mean the ports were free. `grep -E` fixed it.
- **The server saw the old DNS answer.** `host srv050.dyn.oulu.net` on the server returned `192.168.0.1`, the example address from Hurricane Electric's docs, while the browser already got the right one. Asking `ns1.he.net` directly showed `195.148.20.88`: the server's resolver was only caching the old answer (TTL).
- **The key in the certificate package was world-readable.** Files from a download should not be used as they come. `install -m 600` sets the right mode in the same step as the copy.
- **`proxy_pass` with or without a trailing slash** decides whether Nginx strips the location prefix. Week 5 needed the slash, SearXNG needs it without.
