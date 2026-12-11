#!/bin/bash
# Default-deny egress firewall for the dev container.
#
# Derived from Anthropic's reference init-firewall.sh (anthropics/claude-code,
# .devcontainer/, commit d945a61). Changes from the reference:
# - Domains come from allowlist files, not a hard-coded list:
#     /usr/local/share/code-container/allowlist.txt  (seed, from this repo)
#     /var/lib/code-container/allowlist.txt          (added with `allow`)
# - Outbound policy is DROP before any domain is resolved, so a failure
#   partway leaves the network closed rather than open.
# - A domain that doesn't resolve is skipped with a warning instead of
#   aborting the whole firewall.
# - The Mac is reachable only on the model servers' ports (oMLX 8000,
#   Ollama 11434), not the whole host network, and outbound SSH is no longer
#   open to every address (GitHub's ranges are allowed on all ports, which
#   covers git over SSH).
# - IPv6 egress is dropped, so it can't bypass the IPv4 rules.
# - `--add <domain>` appends to the local allowlist (after a typed
#   confirmation on a terminal) and rebuilds the rules.
#
# Usage: init-firewall.sh            rebuild the firewall
#        init-firewall.sh --add DOM  allow DOM (asks to confirm), then rebuild
set -euo pipefail  # Exit on error, undefined vars, and pipeline failures
IFS=$'\n\t'       # Stricter word splitting

SEED_LIST=/usr/local/share/code-container/allowlist.txt
LOCAL_LIST=/var/lib/code-container/allowlist.txt
# Model servers on the Mac: oMLX (Qwen4, the default) and Ollama (fallback).
MODEL_PORTS=(8000 11434)
DOMAIN_RE='^([a-zA-Z0-9]([a-zA-Z0-9-]{0,61}[a-zA-Z0-9])?\.)+[a-zA-Z]{2,63}$'

if [ "$(id -u)" -ne 0 ]; then
    echo "ERROR: run as root (sudo $0)" >&2
    exit 1
fi

if [ "${1:-}" = "--add" ]; then
    domain="${2:-}"
    domain="${domain,,}"
    if [[ ! "$domain" =~ $DOMAIN_RE ]]; then
        echo "ERROR: not a domain name: '${2:-}'" >&2
        exit 1
    fi
    # A speed bump against an agent widening its own egress: adding a domain
    # needs a person typing at a terminal. It is not a hard boundary (see
    # README, "Editing the allowlist").
    if [ ! -t 0 ]; then
        echo "ERROR: allow must be run by a person in a terminal" >&2
        exit 1
    fi
    read -r -p "Let the agents reach $domain? Type yes to confirm: " answer
    if [ "$answer" != "yes" ]; then
        echo "Not added."
        exit 1
    fi
    mkdir -p "$(dirname "$LOCAL_LIST")"
    touch "$LOCAL_LIST"
    if grep -qxF "$domain" "$LOCAL_LIST" || grep -qxF "$domain" "$SEED_LIST"; then
        echo "$domain is already in the allowlist; reloading."
    else
        echo "$domain" >> "$LOCAL_LIST"
        echo "Added $domain to $LOCAL_LIST"
    fi
    chmod 0644 "$LOCAL_LIST"
elif [ $# -gt 0 ]; then
    echo "Usage: $0 [--add <domain>]" >&2
    exit 1
fi

# 1. Extract Docker DNS info BEFORE any flushing
DOCKER_DNS_RULES=$(iptables-save -t nat | grep "127\.0\.0\.11" || true)

# Flush existing rules and delete existing ipsets
iptables -F
iptables -X
iptables -t nat -F
iptables -t nat -X
iptables -t mangle -F
iptables -t mangle -X
ipset destroy allowed-domains 2>/dev/null || true

# 2. Selectively restore ONLY internal Docker DNS resolution
if [ -n "$DOCKER_DNS_RULES" ]; then
    echo "Restoring Docker DNS rules..."
    iptables -t nat -N DOCKER_OUTPUT 2>/dev/null || true
    iptables -t nat -N DOCKER_POSTROUTING 2>/dev/null || true
    echo "$DOCKER_DNS_RULES" | xargs -L 1 iptables -t nat
else
    echo "No Docker DNS rules to restore"
fi

# First allow DNS and localhost before any restrictions
# Allow outbound DNS
iptables -A OUTPUT -p udp --dport 53 -j ACCEPT
# Allow inbound DNS responses
iptables -A INPUT -p udp --sport 53 -j ACCEPT
# Allow localhost
iptables -A INPUT -i lo -j ACCEPT
iptables -A OUTPUT -o lo -j ACCEPT

# code-container: allow established traffic and close everything else NOW,
# before the slower steps below, so the firewall fails closed.
iptables -A INPUT -m state --state ESTABLISHED,RELATED -j ACCEPT
iptables -A OUTPUT -m state --state ESTABLISHED,RELATED -j ACCEPT
iptables -P INPUT DROP
iptables -P FORWARD DROP
iptables -P OUTPUT DROP

# code-container: drop IPv6 too (loopback excepted), if the kernel has it.
if command -v ip6tables >/dev/null && ip6tables -L >/dev/null 2>&1; then
    ip6tables -F
    ip6tables -A INPUT -i lo -j ACCEPT
    ip6tables -A OUTPUT -o lo -j ACCEPT
    ip6tables -P INPUT DROP
    ip6tables -P FORWARD DROP
    ip6tables -P OUTPUT DROP
fi

# Create ipset with CIDR support
ipset create allowed-domains hash:net

# Get host IP from default route
HOST_IP=$(ip route | grep default | cut -d" " -f3)
if [ -z "$HOST_IP" ]; then
    echo "ERROR: Failed to detect host IP"
    exit 1
fi
HOST_NETWORK=$(echo "$HOST_IP" | sed "s/\.[0-9]*$/.0\/24/")
echo "Host network detected as: $HOST_NETWORK"
# Inbound from the host network (VS Code, port forwarding). Outbound to it is
# not opened: only the model servers on the Mac, below.
iptables -A INPUT -s "$HOST_NETWORK" -j ACCEPT

# code-container: the model servers on the Mac, on their ports only. On
# Docker Desktop host.docker.internal is not the default gateway, so resolve it.
MAC_IPS=$(getent ahostsv4 host.docker.internal | awk '{print $1}' | sort -u || true)
if [ -z "$MAC_IPS" ]; then
    echo "WARNING: host.docker.internal doesn't resolve; using the gateway $HOST_IP for the model servers"
    MAC_IPS="$HOST_IP"
fi
while read -r ip; do
    for port in "${MODEL_PORTS[@]}"; do
        echo "Allowing the Mac's model server at $ip:$port"
        iptables -A OUTPUT -p tcp -d "$ip" --dport "$port" -j ACCEPT
    done
done <<< "$MAC_IPS"

# Then allow only specific outbound traffic to allowed domains
iptables -A OUTPUT -m set --match-set allowed-domains dst -j ACCEPT

# Explicitly REJECT all other outbound traffic for immediate feedback
iptables -A OUTPUT -j REJECT --reject-with icmp-admin-prohibited

# Fetch GitHub meta information and aggregate + add their IP ranges.
# code-container: the network is already closed, so allow this one fetch
# through a temporary rule for api.github.com.
echo "Fetching GitHub IP ranges..."
GH_API_IPS=$(dig +noall +answer A api.github.com | awk '$4 == "A" {print $5}')
for ip in $GH_API_IPS; do ipset add allowed-domains "$ip" 2>/dev/null || true; done
gh_ranges=$(curl -s --connect-timeout 10 https://api.github.com/meta || true)
if [ -z "$gh_ranges" ]; then
    echo "ERROR: Failed to fetch GitHub IP ranges"
    exit 1
fi

if ! echo "$gh_ranges" | jq -e '.web and .api and .git' >/dev/null; then
    echo "ERROR: GitHub API response missing required fields"
    exit 1
fi

echo "Processing GitHub IPs..."
while read -r cidr; do
    if [[ ! "$cidr" =~ ^[0-9]{1,3}\.[0-9]{1,3}\.[0-9]{1,3}\.[0-9]{1,3}/[0-9]{1,2}$ ]]; then
        echo "ERROR: Invalid CIDR range from GitHub meta: $cidr"
        exit 1
    fi
    echo "Adding GitHub range $cidr"
    ipset add allowed-domains "$cidr" -exist
done < <(echo "$gh_ranges" | jq -r '(.web + .api + .git)[]' | aggregate -q)

# code-container: resolve and add every domain in the allowlist files.
# Format: one domain per line; '#' starts a comment.
read_allowlist() {
    local f
    for f in "$SEED_LIST" "$LOCAL_LIST"; do
        [ -f "$f" ] || continue
        sed -e 's/#.*//' -e 's/[[:space:]]//g' "$f" | tr 'A-Z' 'a-z' | grep -v '^$' || true
    done | sort -u
}

skipped=()
while read -r domain; do
    [ -n "$domain" ] || continue
    if [[ ! "$domain" =~ $DOMAIN_RE ]]; then
        echo "WARNING: skipping '$domain': not a domain name"
        skipped+=("$domain")
        continue
    fi
    echo "Resolving $domain..."
    ips=$(dig +noall +answer A "$domain" | awk '$4 == "A" {print $5}')
    if [ -z "$ips" ]; then
        echo "WARNING: Failed to resolve $domain; skipping it"
        skipped+=("$domain")
        continue
    fi

    while read -r ip; do
        if [[ ! "$ip" =~ ^[0-9]{1,3}\.[0-9]{1,3}\.[0-9]{1,3}\.[0-9]{1,3}$ ]]; then
            echo "ERROR: Invalid IP from DNS for $domain: $ip"
            exit 1
        fi
        echo "Adding $ip for $domain"
        ipset add allowed-domains "$ip" -exist
    done < <(echo "$ips")
done < <(read_allowlist)

echo "Firewall configuration complete"
if [ ${#skipped[@]} -gt 0 ]; then
    echo "WARNING: these allowlist entries were skipped: ${skipped[*]}"
fi
echo "Verifying firewall rules..."
if curl --connect-timeout 5 https://example.com >/dev/null 2>&1; then
    echo "ERROR: Firewall verification failed - was able to reach https://example.com"
    exit 1
else
    echo "Firewall verification passed - unable to reach https://example.com as expected"
fi

# Verify GitHub API access
if ! curl --connect-timeout 5 https://api.github.com/zen >/dev/null 2>&1; then
    echo "ERROR: Firewall verification failed - unable to reach https://api.github.com"
    exit 1
else
    echo "Firewall verification passed - able to reach https://api.github.com as expected"
fi
