#!/usr/bin/env python3
"""
Quick Emitter Scaling Tool
A Python alternative to the bash script with enhanced features
"""

import subprocess
import json
import time
import sys
import os
from pathlib import Path

def run_command(cmd, capture_output=True):
    """Run shell command and return output"""
    try:
        result = subprocess.run(cmd, shell=True, capture_output=capture_output, text=True)
        return result.returncode == 0, result.stdout, result.stderr
    except Exception as e:
        return False, "", str(e)

def generate_nginx_config(num_instances):
    """Generate nginx.conf from template"""
    template_path = Path("nginx.conf.template")
    config_path = Path("nginx.conf")

    if not template_path.exists():
        print("❌ nginx.conf.template not found")
        return False

    # Generate upstream servers
    upstream_servers = ""
    for i in range(1, num_instances + 1):
        upstream_servers += f"        server infra-emitter-{i}:8000;\n"

    # Read template and replace placeholder
    with open(template_path, 'r') as f:
        template = f.read()

    config_content = template.replace("{{UPSTREAM_SERVERS}}", upstream_servers)

    # Write nginx.conf
    with open(config_path, 'w') as f:
        f.write(config_content)

    print(f"✅ Generated nginx.conf for {num_instances} instances")
    return True

def scale_emitters(instances):
    """Scale emitter services"""
    print(f"🚀 Scaling to {instances} emitter instance(s)...")

    # Generate nginx config
    if not generate_nginx_config(instances):
        return False

    # Stop existing services
    print("🛑 Stopping existing services...")
    success, _, _ = run_command("docker-compose down")
    if not success:
        print("❌ Failed to stop services")
        return False

    # Start services with scaling
    print(f"🚀 Starting {instances} emitter instances...")
    success, _, stderr = run_command(f"docker-compose up -d --build --scale emitter={instances}")
    if not success:
        print(f"❌ Failed to start services: {stderr}")
        return False

    return True

def wait_for_services(instances, timeout=60):
    """Wait for all services to be healthy"""
    print("⏳ Waiting for services to be ready...")

    start_time = time.time()

    while time.time() - start_time < timeout:
        all_ready = True

        # Check emitter instances
        for i in range(1, instances + 1):
            success, _, _ = run_command(f"docker exec infra-emitter-{i} curl -f http://localhost:8000/health", capture_output=True)
            if not success:
                all_ready = False
                break

        # Check nginx
        if all_ready:
            success, _, _ = run_command("curl -f http://localhost:80/health", capture_output=True)
            if not success:
                all_ready = False

        if all_ready:
            print("✅ All services are ready!")
            return True

        time.sleep(2)
        print(".", end="", flush=True)

    print("\n❌ Timeout waiting for services")
    return False

def test_load_balancing(instances):
    """Test load balancing with quick requests"""
    print("🧪 Testing load balancing...")

    instance_counts = {}
    total_requests = 20

    for i in range(total_requests):
        success, stdout, _ = run_command(
            'curl -s -X POST "http://localhost:80/ingest" '
            '-H "Content-Type: application/json" '
            '-d \'{"ip": "192.168.1.100", "risk_score": 50}\' | '
            'python3 -c "import sys, json; print(json.load(sys.stdin).get(\'instance\', \'error\'))"'
        )

        if success and stdout.strip() != "error":
            instance_id = stdout.strip()
            instance_counts[instance_id] = instance_counts.get(instance_id, 0) + 1

        print(".", end="", flush=True)

    print(f"\n📊 Load distribution across {total_requests} requests:")

    if len(instance_counts) == instances:
        print(f"✅ All {instances} instances received requests")
        for instance, count in instance_counts.items():
            percentage = (count / total_requests) * 100
            print(f"   Instance {instance[-12:]}: {count} requests ({percentage:.1f}%)")
    else:
        print(f"❌ Only {len(instance_counts)} instances received requests (expected {instances})")
        for instance, count in instance_counts.items():
            print(f"   Instance {instance[-12:]}: {count} requests")

    return len(instance_counts) == instances

def show_status():
    """Show current system status"""
    print("📊 Current Status:")
    print("=" * 40)

    # Show running containers
    success, stdout, _ = run_command(
        'docker ps --format "table {{.Names}}\t{{.Status}}" | grep -E "(emitter|nginx|rabbitmq)"'
    )
    if success:
        print("Running containers:")
        print(stdout)

    # Show nginx upstream config
    if Path("nginx.conf").exists():
        success, stdout, _ = run_command("grep -A 10 'upstream emitter_servers' nginx.conf")
        if success:
            print("\nNginx upstream configuration:")
            print(stdout)

def main():
    """Main function"""
    if len(sys.argv) < 2:
        print("Usage: python3 quick-scale.py <command> [options]")
        print("Commands:")
        print("  scale <N>     - Scale to N emitter instances (1-10)")
        print("  status        - Show current system status")
        print("  test          - Quick load balance test")
        print("  help          - Show this help")
        sys.exit(1)

    command = sys.argv[1].lower()

    if command == "scale":
        if len(sys.argv) < 3:
            print("Usage: python3 quick-scale.py scale <number_of_instances>")
            sys.exit(1)

        try:
            instances = int(sys.argv[2])
            if instances < 1 or instances > 10:
                print("❌ Please provide a number between 1 and 10")
                sys.exit(1)
        except ValueError:
            print("❌ Please provide a valid number")
            sys.exit(1)

        # Execute scaling
        if scale_emitters(instances):
            if wait_for_services(instances):
                test_load_balancing(instances)
                show_status()
                print(f"\n✅ Successfully scaled to {instances} emitter instance(s)!")
                print("🌐 Access: http://localhost:80")
                print("🐰 RabbitMQ: http://localhost:15672")
            else:
                print("❌ Services failed to start properly")
                sys.exit(1)
        else:
            print("❌ Scaling failed")
            sys.exit(1)

    elif command == "status":
        show_status()

    elif command == "test":
        # Quick test with current setup
        success, stdout, _ = run_command("docker ps | grep emitter | wc -l")
        if success:
            instances = int(stdout.strip())
            if instances > 0:
                test_load_balancing(instances)
            else:
                print("❌ No emitter instances running")
        else:
            print("❌ Cannot determine current instance count")

    elif command == "help":
        print("🔧 Quick Emitter Scaling Tool")
        print("=" * 30)
        print("Scale your emitter instances dynamically:")
        print("")
        print("Examples:")
        print("  python3 quick-scale.py scale 5    # Scale to 5 instances")
        print("  python3 quick-scale.py status     # Show current status")
        print("  python3 quick-scale.py test       # Test load balancing")

    else:
        print(f"❌ Unknown command: {command}")
        print("Use 'python3 quick-scale.py help' for usage information")
        sys.exit(1)

if __name__ == "__main__":
    main()