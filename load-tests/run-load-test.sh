#!/bin/bash
# Load Test Runner

API_URL="${API_URL:-https://llm-api.enjimenez.com}"
USERS="${USERS:-10}"
SPAWN_RATE="${SPAWN_RATE:-2}"
DURATION="${DURATION:-5m}"
OUTPUT_DIR="load-tests/results/$(date +%Y%m%d_%H%M%S)"

mkdir -p "$OUTPUT_DIR"

echo "=============================================="
echo "LLM API Load Test"
echo "=============================================="
echo "API URL: $API_URL"
echo "Users: $USERS"
echo "Spawn Rate: $SPAWN_RATE"
echo "Duration: $DURATION"
echo "Output: $OUTPUT_DIR"
echo ""

cd load-tests/locust

# Install dependencies
pip install -r requirements.txt -q

# Run Locust
locust -f locustfile.py \
    --host "$API_URL" \
    --users "$USERS" \
    --spawn-rate "$SPAWN_RATE" \
    --run-time "$DURATION" \
    --headless \
    --csv="../results/$(basename $OUTPUT_DIR)/test" \
    --html="../results/$(basename $OUTPUT_DIR)/report.html"

echo ""
echo "Results saved to: $OUTPUT_DIR"
echo "View report: $OUTPUT_DIR/report.html"
