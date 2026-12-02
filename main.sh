#!/bin/bash

# =========================================================
# dnsBench - Test and rank DNS servers by speed
# =========================================================

VERSION="0.1"

# Terminal colors
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[0;33m'
BLUE='\033[0;36m'
BOLD='\033[1m'
NC='\033[0m' # No Color

# DNS test servers, as "Name|IP"
# (plain array rather than `declare -A`, which needs bash 4+;
#  macOS still ships bash 3.2)
DNS_SERVERS=(
  "Cloudflare|1.1.1.1"
  "Google|8.8.8.8"
  "Quad9|9.9.9.9"
  "OpenDNS|208.67.222.222"
  "AdGuard|94.140.14.14"
  "CleanBrowsing|185.228.168.168"
  "Comodo|8.26.56.26"
  "Level3|4.2.2.2"
  "ControlD|76.76.2.0"
)

# Test domains - popular websites
TEST_DOMAINS=(
  "google.com"
  "facebook.com"
  "amazon.com"
  "youtube.com"
  "wikipedia.org"
  "reddit.com"
  "netflix.com"
  "github.com"
)

TESTS_PER_DOMAIN=3

# Results, as "avg_ms|Name|IP"
RESULTS=()

# Print header
print_header() {
  clear
  echo -e "${BOLD}${BLUE}"
  echo "
      ▌    ▄       ▌ 
     ▛▌▛▌▛▘▙▘█▌▛▌▛▘▛▌  github.com/tushgaurav/dns-bench
     ▙▌▌▌▄▌▙▘▙▖▌▌▙▖▌▌ Test and rank DNS servers by speed.         
  "
  echo "╔═══════════════════════════════════════════════════════════╗"
  echo "║                   Starting dnsBench v$VERSION                  ║"
  echo "╚═══════════════════════════════════════════════════════════╝"
  echo ""
  private_ip=$(get_private_ip)
  public_ip=$(get_public_ip)
  echo -e "${YELLOW}Your Private IP: ${BOLD}${private_ip}${NC}"
  echo -e "${YELLOW}Your Public IP:  ${BOLD}${public_ip}${NC}"
  echo ""
  echo -e "${YELLOW}Testing ${#DNS_SERVERS[@]} DNS servers with ${#TEST_DOMAINS[@]} domains...${NC}"
  echo ""
}

get_private_ip() {
    local addr=""
    if command -v ip &> /dev/null; then
      # Linux
      addr=$(ip addr show | grep "inet " | grep -v "127.0.0.1" | awk '{print $2}' | cut -d"/" -f1 | head -n 1)
    elif [ "$(uname)" = "Darwin" ]; then
      # macOS: address of the interface carrying the default route
      local iface
      iface=$(route -n get default 2>/dev/null | awk '/interface:/ {print $2}')
      [ -n "$iface" ] && addr=$(ipconfig getifaddr "$iface" 2>/dev/null)
    fi
    echo "${addr:-unknown}"
}

get_public_ip() {
    local addr
    addr=$(curl -s --max-time 3 https://api.ipify.org)
    echo "${addr:-unknown}"
}

DNS_FACTS=(
  "DNS was created in 1983 by Paul Mockapetris at USC to solve the problem of manually maintaining HOSTS.txt files."
  "The first DNS name server, JEEVES, was created in 1984 at the University of Wisconsin."
  "Before DNS, people had to memorize IP addresses or consult a central HOSTS.txt file that mapped names to addresses."
  "DNS queries can be either recursive or iterative, affecting how name resolution is performed."
  "The maximum length of a domain name is 253 characters, including dots."
  "A single DNS label (part between dots) cannot exceed 63 characters."
  "DNS uses port 53 by default for both UDP and TCP communications."
  "DNS primarily uses UDP because it's faster, and falls back to TCP when a response is too big for UDP (originally 512 bytes; EDNS0 raised that limit)."
  "The DNS hierarchy is structured like an inverted tree, with the root zone at the top."
  "DNS records have a TTL (Time To Live) value that determines how long they can be cached."
  "Google's public DNS (8.8.8.8) handles over 1 trillion queries per day."
  "DNSSEC (DNS Security Extensions) was introduced in 1997 to add security to DNS."
  "The first domain name ever registered was Symbolics.com on March 15, 1985."
  "There are 13 root server identities, labeled A through M, but anycast spreads them across more than 1,500 machines worldwide."
  "DNS resolution typically takes between 20-120 milliseconds in optimal conditions."
  "The DNS system processes billions of queries every day globally."
  "Cloudflare's 1.1.1.1 DNS service was launched on April 1, 2018 (not an April Fools' joke!)."
  "The most common DNS attack is DNS cache poisoning, first identified in 1990."
  "Over 370 million domain names were registered across all top-level domains by Q3 2020."
  "A single DNS query can trigger multiple additional queries behind the scenes."
  "DNS over HTTPS (DoH) was standardized in RFC 8484 in October 2018."
  "The concept of Round-Robin DNS for load balancing was introduced in the late 1980s."
  "The DNS root zone was originally managed by one person, Jon Postel, until 1998."
  "ICANN was formed in 1998 to oversee the DNS root zone and domain name system."
  "The DNS protocol specifications are defined in RFC 1034 and RFC 1035."
  "The average DNS query generates about 100 bytes of traffic."
  "The first country code top-level domain (ccTLD) was .us, created in 1985."
  "DNS pinning is a security feature in browsers to prevent DNS rebinding attacks."
  "The longest possible DNS name can contain up to 127 levels."
  "Unicode domain names must be converted to Punycode for DNS to process them."
  "The DNS system is often called the 'phone book of the Internet.'"
  "DNS servers can handle both forward (name to IP) and reverse (IP to name) lookups."
  "The DNS protocol was designed to be extensible, allowing new record types to be added."
  "Many ISPs perform DNS hijacking to display custom error pages or advertisements."
  "Private DNS zones allow organizations to use custom domain names internally."
  "DNS amplification attacks can multiply traffic by up to 54 times its original size."
  "The .com TLD has over 150 million registered domains as of 2021."
  "DNS was designed to be a distributed system to avoid single points of failure."
  "Some DNS providers offer analytics about query patterns and performance."
  "Modern DNS implementations support EDNS (Extension Mechanisms for DNS)."
)

get_dns_fact() {
    echo "${DNS_FACTS[RANDOM % ${#DNS_FACTS[@]}]}"
}

test_dns_server() {
  local dns_name=$1
  local dns_ip=$2
  local total_time=0
  local tests_count=0
  local failures=0

  echo -e "${BLUE}Testing ${BOLD}$dns_name${NC} ${BLUE}($dns_ip)...${NC}"
  
  for domain in "${TEST_DOMAINS[@]}"; do
    for ((i=1; i<=TESTS_PER_DOMAIN; i++)); do
      # Use dig to query the DNS server and measure time
      result=$(dig @$dns_ip $domain +stats 2>/dev/null)
      
      # Check if the query was successful (at least one answer)
      if [ $? -eq 0 ] && echo "$result" | grep -E -q 'ANSWER: [1-9][0-9]*'; then
        # Extract query time (in ms)
        query_time=$(echo "$result" | grep "Query time:" | awk '{print $4}')
        total_time=$((total_time + query_time))
        tests_count=$((tests_count + 1))
        echo -ne "\r${YELLOW}Progress: Testing $domain ($i/$TESTS_PER_DOMAIN) - ${query_time}ms${NC}     "
      else
        failures=$((failures + 1))
        echo -ne "\r${RED}Failed: $domain ($i/$TESTS_PER_DOMAIN)${NC}     "
      fi
      
      # Small delay between tests
      sleep 0.2
    done
  done
  
  echo -ne "\r${GREEN}Completed: Average response time: "
  
  # Calculate average if we have successful tests
  if [ $tests_count -gt 0 ]; then
    avg_time=$(echo "scale=2; $total_time / $tests_count" | bc)
    echo -e "${BOLD}${avg_time}ms${NC} (${tests_count} successful queries, ${failures} failures)${NC}"
    RESULTS+=("$avg_time|$dns_name|$dns_ip")
  else
    echo -e "${RED}Failed (all queries failed)${NC}"
    RESULTS+=("9999|$dns_name|$dns_ip")
  fi
}

# Function to display results
display_results() {
  echo ""
  echo -e "${BOLD}${BLUE}╔═══════════════════════════════════════════════════════════╗"
  echo -e "║                      RESULTS SUMMARY                      ║"
  echo -e "╚═══════════════════════════════════════════════════════════╝${NC}"
  echo ""
  echo -e "${BOLD}Rank  DNS Provider          IP Address         Avg Response${NC}"
  echo -e "${BOLD}----  -------------------  ----------------  -------------${NC}"
  
  # Sort results by speed (lowest first)
  rank=1
  while IFS='|' read -r avg_time dns_name dns_ip; do
    # Skip failed servers
    if [ "$avg_time" == "9999" ]; then
      continue
    fi

    # Color coding for results
    if [ $rank -eq 1 ]; then
      color="${GREEN}"
    elif [ $rank -eq 2 ] || [ $rank -eq 3 ]; then
      color="${YELLOW}"
    else
      color="${NC}"
    fi
    
    printf "${color}%-5s %-20s %-17s %8.2fms${NC}\n" "$rank" "$dns_name" "$dns_ip" "$avg_time"
    rank=$((rank + 1))
  done < <(printf '%s\n' "${RESULTS[@]}" | sort -t'|' -k1,1n)
  
  echo ""
  echo -e "${BLUE}${BOLD}Recommendation:${NC} Use the fastest DNS server for better browsing experience."
  echo -e "${YELLOW}Note: Results may vary based on your location and network conditions.${NC}"
  dns_fact=$(get_dns_fact)
  echo -e "${YELLOW}${dns_fact}${NC}"
  echo ""
}

check_requirements() {
  if ! command -v dig &> /dev/null; then
    echo -e "${RED}Error: 'dig' command not found. Please install dnsutils or bind-utils.${NC}"
    echo "  For Debian/Ubuntu: sudo apt install dnsutils"
    echo "  For CentOS/RHEL: sudo yum install bind-utils"
    exit 1
  fi
  
  if ! command -v bc &> /dev/null; then
    echo -e "${RED}Error: 'bc' command not found. Please install bc.${NC}"
    echo "  For Debian/Ubuntu: sudo apt install bc"
    echo "  For CentOS/RHEL: sudo yum install bc"
    exit 1
  fi

  if ! command -v curl &> /dev/null; then
    echo -e "${RED}Error: 'curl' command not found. Please install curl.${NC}"
    echo "  For Debian/Ubuntu: sudo apt install curl"
    echo "  For CentOS/RHEL: sudo yum install curl"
    exit 1
  fi
}

main() {
  check_requirements
  print_header
  
  for entry in "${DNS_SERVERS[@]}"; do
    test_dns_server "${entry%%|*}" "${entry#*|}"
  done
  
  display_results
}

main

exit 0