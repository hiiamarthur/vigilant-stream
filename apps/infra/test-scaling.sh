#!/bin/bash

# Comprehensive Scaling Test Script
# Tests different emitter instance counts and measures performance

set -e

echo "🧪 Dynamic Emitter Scaling Test Suite"
echo "======================================"

# Test configurations
INSTANCE_COUNTS=(1 2 3 5 8)
TEST_REQUESTS=100

# Function to run performance test for given instance count
run_performance_test() {
    local instances=$1
    echo
    echo "🔍 Testing with $instances emitter instance(s)..."
    echo "-------------------------------------------"

    # Scale and configure
    ./scale-emitters.sh $instances

    # Wait a bit for stabilization
    sleep 5

    # Run performance test
    cd ../emitter

    # Update test script for current configuration
    sed -i.bak "s/TEST_MESSAGES = [0-9]*/TEST_MESSAGES = $TEST_REQUESTS/" loadBalanceTest.py

    echo "🏃 Running performance test with $TEST_REQUESTS requests..."

    # Capture output and extract key metrics
    OUTPUT=$(python loadBalanceTest.py 2>&1)
    echo "$OUTPUT"

    # Extract metrics using grep and awk
    THROUGHPUT=$(echo "$OUTPUT" | grep "Throughput:" | awk '{print $2}')
    INSTANCE_COUNT=$(echo "$OUTPUT" | grep -c "Instance.*:" || echo "0")
    SUCCESS_RATE=$(echo "$OUTPUT" | grep "Successful requests:" | awk -F'/' '{print $1}' | awk '{print $NF}')

    # Store results
    echo "$instances,$INSTANCE_COUNT,$SUCCESS_RATE,$THROUGHPUT" >> ../infra/test_results.csv

    # Restore original test configuration
    mv loadBalanceTest.py.bak loadBalanceTest.py 2>/dev/null || true

    cd ../infra

    echo "✅ Test complete for $instances instance(s)"
    echo "   Throughput: $THROUGHPUT req/sec"
    echo "   Active instances: $INSTANCE_COUNT"
    echo "   Success rate: $SUCCESS_RATE/$TEST_REQUESTS"
}

# Function to generate summary report
generate_report() {
    echo
    echo "📊 SCALING TEST SUMMARY REPORT"
    echo "==============================="
    echo
    printf "%-12s %-15s %-15s %-15s %-15s\n" "Instances" "Active" "Success Rate" "Throughput" "Efficiency"
    printf "%-12s %-15s %-15s %-15s %-15s\n" "---------" "------" "------------" "----------" "----------"

    while IFS=, read -r instances active success throughput; do
        if [ "$instances" != "Instances" ]; then  # Skip header
            efficiency=$(echo "scale=2; $throughput / $instances" | bc -l 2>/dev/null || echo "N/A")
            printf "%-12s %-15s %-15s %-15s %-15s\n" "$instances" "$active" "$success/$TEST_REQUESTS" "${throughput} req/s" "${efficiency} req/s/inst"
        fi
    done < test_results.csv

    echo
    echo "📈 Performance Analysis:"

    # Find best throughput
    BEST_THROUGHPUT=$(tail -n +2 test_results.csv | cut -d',' -f4 | sort -nr | head -1)
    BEST_CONFIG=$(grep "$BEST_THROUGHPUT" test_results.csv | cut -d',' -f1)

    echo "   🏆 Highest throughput: $BEST_THROUGHPUT req/s with $BEST_CONFIG instance(s)"

    # Calculate average efficiency
    TOTAL_EFFICIENCY=0
    COUNT=0
    while IFS=, read -r instances active success throughput; do
        if [ "$instances" != "Instances" ] && [ "$throughput" != "" ]; then
            efficiency=$(echo "scale=2; $throughput / $instances" | bc -l 2>/dev/null || echo "0")
            TOTAL_EFFICIENCY=$(echo "$TOTAL_EFFICIENCY + $efficiency" | bc -l)
            COUNT=$((COUNT + 1))
        fi
    done < test_results.csv

    if [ $COUNT -gt 0 ]; then
        AVG_EFFICIENCY=$(echo "scale=2; $TOTAL_EFFICIENCY / $COUNT" | bc -l)
        echo "   📊 Average efficiency: $AVG_EFFICIENCY req/s per instance"
    fi

    echo
    echo "💡 Recommendations:"
    echo "   • For maximum throughput: Use $BEST_CONFIG instances"
    echo "   • Results saved in: test_results.csv"
    echo "   • View with: column -t -s',' test_results.csv"
}

# Main execution
main() {
    # Check dependencies
    if ! command -v bc &> /dev/null; then
        echo "❌ Error: 'bc' calculator not found. Please install: brew install bc"
        exit 1
    fi

    if ! command -v jq &> /dev/null; then
        echo "❌ Error: 'jq' not found. Please install: brew install jq"
        exit 1
    fi

    # Make scripts executable
    chmod +x scale-emitters.sh

    # Initialize results file
    echo "Instances,Active,Success,Throughput" > test_results.csv

    echo "🚀 Starting comprehensive scaling tests..."
    echo "Will test with: ${INSTANCE_COUNTS[*]} instance(s)"
    echo "Requests per test: $TEST_REQUESTS"
    echo

    # Run tests for each configuration
    for instances in "${INSTANCE_COUNTS[@]}"; do
        run_performance_test $instances
        sleep 2  # Brief pause between tests
    done

    # Generate final report
    generate_report

    echo
    echo "✅ All scaling tests completed!"
    echo "🎯 Use ./scale-emitters.sh [N] to set any configuration"
}

# Execute main function
main "$@"