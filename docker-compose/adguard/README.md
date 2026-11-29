# Debian DNS
> Most systems already bind :53 so we must disable systemd-resolv to deploy another DNS

1. Disable the service (might come back on system update):  
```
sudo systemctl stop systemd-resolved  
sudo systemctl disable systemd-resolved  
sudo systemctl mask systemd-resolved  
sudo rm /etc/resolv.conf  
echo "nameserver 1.1.1.1" | sudo tee /etc/resolv.conf  
```

1. Disable the listener:  
- Edit /etc/systemd/resolved.conf:
```
DNSStubListener=no
# DNS=127.0.0.1
```
- sudo systemctl restart systemd-resolved 



# Router DHCP
In your router’s DHCP settings
In DHCP settings and in Internet settings:
- Primary DNS = OMV server IP (e.g. 192.168.2.2).
- Secondary DNS = Cloudflare (1.1.1.1) as fallback.
Reboot clients or renew DHCP leases.

# Test
sudo apt install dnsutils  
nslookup example.com  
dig example.com  
resolvectl status

# create crtificates for custom ssl authentication (key, certificate and intermediate)
If we need certificates on a domain, but only internal network access:
- set adguard rewrite dns registry.example.com to point to local address 192.168.2.2 (reverse proxy)
- set reverse proxy to forward registry.example.com to 192.168.2.2:5000, and set access control list with 192.168.2.0/24

For all others set:
- adguard rewrite dns *.home.arpa -> 192.168.2.2 (reverse proxy)
- set reverse proxy for each service: portainer.home.arpa -> 192.168.2.2:9000 with ACL 192.168.2.0/24
