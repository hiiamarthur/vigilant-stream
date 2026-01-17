#!/bin/bash

# Dynamic Emitter Scaling Script
# Usage: ./scale-emitters.sh [number_of_instances]

set -e

# Default to 3 instances if not specified
INSTANCES=${1:-3}

echo "🚀 Scaling emitters to $INSTANCES instances..."

# Validate input
if ! [[ "$INSTANCES" =~ ^[0-9]+$ ]] || [ "$INSTANCES" -lt 1 ] || [ "$INSTANCES" -gt 10 ]; then
    echo "❌ Error: Please provide a number between 1 and 10"
    exit 1
fi

# Generate upstream servers for nginx config
generate_nginx_config() {
    local num_instances=$1
    local upstream_servers=""

    for ((i=1; i<=num_instances; i++)); do
        upstream_servers="${upstream_servers}        server infra-emitter-${i}:8000;\n"
    done

    # Replace placeholder in template with generated servers
    sed "s|{{UPSTREAM_SERVERS}}|${upstream_servers}|g" nginx.conf.template > nginx.conf

    echo "✅ Generated nginx.conf for $num_instances instances"
}

# Function to wait for services to be healthy
wait_for_services() {
    echo "⏳ Waiting for services to be ready..."

    # Wait for emitter instances
    for ((i=1; i<=INSTANCES; i++)); do
        echo "   Waiting for emitter-$i..."
        timeout 60 bash -c "until docker exec infra-emitter-$i curl -f http://localhost:8000/health >/dev/null 2>&1; do sleep 1; done" || {
            echo "❌ Timeout waiting for emitter-$i"
            exit 1
        }
    done

    # Wait for nginx
    echo "   Waiting for nginx..."
    timeout 30 bash -c "until curl -f http://localhost:80/health >/dev/null 2>&1; do sleep 1; done" || {
        echo "❌ Timeout waiting for nginx"
        exit 1
    }

    echo "✅ All services are ready!"
}

# Function to test load balancing
test_load_balance() {
    echo "🧪 Testing load balancing..."

    # Make several requests to verify distribution
    echo "   Making 30 test requests..."
    for i in {1..30}; do
        response=$(curl -s -X POST "http://localhost:80/ingest" \
            -H "Content-Type: application/json" \
            -d '{"ip": "192.168.1.100", "risk_score": 50}' | jq -r .instance 2>/dev/null || echo "error")
        echo -n "."
        if [ $((i % 10)) -eq 0 ]; then echo; fi
    done
    echo
    echo "✅ Load balance test completed"
}

# Main execution
main() {
    echo "🔧 Dynamic Emitter Scaling Tool"
    echo "================================"

    # Generate nginx configuration
    generate_nginx_config $INSTANCES

    # Stop existing services
    echo "🛑 Stopping existing services..."
    docker-compose down -v

    # Start services with scaling
    echo "🚀 Starting $INSTANCES emitter instances..."
    docker-compose up -d --build --scale emitter=$INSTANCES

    # Wait for services to be ready
    wait_for_services

    # Show running containers
    echo "📊 Running containers:"
    docker ps --format "table {{.Names}}\t{{.Image}}\t{{.Status}}" | grep -E "(emitter|nginx|rabbitmq)"

    # Test load balancing
    test_load_balance

    echo
    echo "✅ Setup complete!"
    echo "🌐 Nginx load balancer: http://localhost:80"
    echo "🐰 RabbitMQ management: http://localhost:15672 (guest/guest)"
    echo "📈 Test with: cd ../emitter && python loadBalanceTest.py"
}

# Execute main function
main "$@"