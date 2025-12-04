#!/bin/bash
# API Test Script for LLM Application
# Tests all endpoints and measures response times

set -e

API_URL="${API_URL:-https://llm-api.enjimenez.com}"

echo "Testing LLM API at: $API_URL"
echo "=============================================="

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
NC='\033[0m' # No Color

# Results tracking
RESULTS=()

# Function to calculate duration using awk (more portable than bc)
calc_duration() {
    awk "BEGIN {printf \"%.3f\", $2 - $1}"
}

test_endpoint() {
    local name="$1"
    local method="$2"
    local endpoint="$3"
    local data="$4"
    local expected_status="${5:-200}"

    echo -e "\n${YELLOW}=== $name ===${NC}"

    START=$(date +%s.%N)

    if [ "$method" == "GET" ]; then
        RESPONSE=$(curl -s -w "\n%{http_code}" "$API_URL$endpoint")
    else
        RESPONSE=$(curl -s -w "\n%{http_code}" -X POST "$API_URL$endpoint" \
            -H "Content-Type: application/json" \
            -d "$data")
    fi

    END=$(date +%s.%N)
    DURATION=$(calc_duration "$START" "$END")

    HTTP_CODE=$(echo "$RESPONSE" | tail -n1)
    BODY=$(echo "$RESPONSE" | sed '$d')

    if [ "$HTTP_CODE" == "$expected_status" ]; then
        echo -e "${GREEN}Status: $HTTP_CODE (OK)${NC}"
        echo "$BODY" | jq . 2>/dev/null || echo "$BODY" | head -20
        echo -e "${GREEN}Response time: ${DURATION}s${NC}"
        RESULTS+=("$name|PASS|${DURATION}s")
    else
        echo -e "${RED}Status: $HTTP_CODE (Expected: $expected_status)${NC}"
        echo "$BODY" | head -20
        echo -e "${RED}Response time: ${DURATION}s${NC}"
        RESULTS+=("$name|FAIL|${DURATION}s")
    fi
}

# Health check
test_endpoint "Health Check" "GET" "/health"

# Models list
test_endpoint "Available Models" "GET" "/v1/models"

# Chat completion
echo -e "\n${YELLOW}=== Chat Completion Test ===${NC}"
START=$(date +%s.%N)
RESPONSE=$(curl -s -X POST "$API_URL/v1/chat/completions" \
    -H "Content-Type: application/json" \
    -d '{
        "model": "mistralai/Mistral-7B-Instruct-v0.2",
        "messages": [{"role": "user", "content": "Say hello in one sentence."}],
        "max_tokens": 50
    }')
END=$(date +%s.%N)
DURATION=$(calc_duration "$START" "$END")

if echo "$RESPONSE" | jq -e '.choices[0].message.content' > /dev/null 2>&1; then
    echo -e "${GREEN}Status: OK${NC}"
    echo "$RESPONSE" | jq .
    echo -e "${GREEN}Response time: ${DURATION}s${NC}"
    RESULTS+=("Chat Completion|PASS|${DURATION}s")
else
    echo -e "${RED}Status: FAILED${NC}"
    echo "$RESPONSE" | head -20
    echo -e "${RED}Response time: ${DURATION}s${NC}"
    RESULTS+=("Chat Completion|FAIL|${DURATION}s")
fi

# Metrics endpoint
echo -e "\n${YELLOW}=== Metrics Endpoint ===${NC}"
START=$(date +%s.%N)
METRICS=$(curl -s "$API_URL/metrics")
END=$(date +%s.%N)
DURATION=$(calc_duration "$START" "$END")

if [ -n "$METRICS" ]; then
    echo -e "${GREEN}Status: OK${NC}"
    echo "$METRICS" | head -20
    echo "..."
    echo -e "${GREEN}Response time: ${DURATION}s${NC}"
    RESULTS+=("Metrics|PASS|${DURATION}s")
else
    echo -e "${RED}Status: FAILED - No metrics returned${NC}"
    RESULTS+=("Metrics|FAIL|${DURATION}s")
fi

# Summary
echo -e "\n${YELLOW}=============================================="
echo "API Testing Summary"
echo "==============================================${NC}"
printf "\n%-20s %-10s %-15s\n" "Endpoint" "Status" "Response Time"
printf "%-20s %-10s %-15s\n" "--------" "------" "-------------"
for result in "${RESULTS[@]}"; do
    IFS='|' read -r name status time <<< "$result"
    if [ "$status" == "PASS" ]; then
        printf "%-20s ${GREEN}%-10s${NC} %-15s\n" "$name" "$status" "$time"
    else
        printf "%-20s ${RED}%-10s${NC} %-15s\n" "$name" "$status" "$time"
    fi
done

echo -e "\n${YELLOW}Testing Complete${NC}"
