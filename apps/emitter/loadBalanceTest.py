import asyncio
import httpx
import time
import random
from collections import Counter
import json

TARGET_URL = "http://localhost:80"
TEST_MESSAGES = 150


async def test_health_endpoints(client):
    """Test health endpoints to verify instances are accessible"""
    print("Testing health endpoints...")
    for i in range(3):
        try:
            response = await client.get(f"{TARGET_URL}/health")
            if response.status_code == 200:
                data = response.json()
                print(f"Health check {i+1}: {data}")
            else:
                print(f"Health check {i+1}: Error {response.status_code}")
        except Exception as e:
            print(f"Health check {i+1}: Exception {e}")
        await asyncio.sleep(0.1)


async def send_signal(client, task_id, semaphore):
    """Send a single signal and return instance info"""
    async with semaphore:
        data = {
            "ip": f"192.168.1.{random.randint(1, 255)}",
            "risk_score": random.randint(0, 100),
        }
        try:
            response = await client.post(f"{TARGET_URL}/ingest", json=data, timeout=5.0)
            if response.status_code == 200:
                result = response.json()
                return result.get("instance", "unknown")
            else:
                print(f"Error task {task_id}: Status {response.status_code}")
                return None
        except Exception as e:
            print(f"Error task {task_id}: {type(e).__name__}")
            return None


async def test_load_balancing():
    """Test load balancing distribution across emitter instances"""
    semaphore = asyncio.Semaphore(20)  # Limit concurrent requests
    async with httpx.AsyncClient(limits=httpx.Limits(max_connections=50)) as client:

        # Test health endpoints first
        await test_health_endpoints(client)
        print("\n" + "="*60)

        print(f"Starting load balancing test with {TEST_MESSAGES} requests...")
        start_time = time.perf_counter()

        # Send requests and collect instance information
        tasks = [send_signal(client, i, semaphore) for i in range(TEST_MESSAGES)]
        results = await asyncio.gather(*tasks)

        end_time = time.perf_counter()
        duration = end_time - start_time

        # Filter successful requests and count instances
        successful_instances = [r for r in results if r is not None]
        instance_counts = Counter(successful_instances)

        print(f"\nLoad Balancing Test Results:")
        print(f"{'='*60}")
        print(f"Total requests: {TEST_MESSAGES}")
        print(f"Successful requests: {len(successful_instances)}")
        print(f"Failed requests: {TEST_MESSAGES - len(successful_instances)}")
        print(f"Test duration: {duration:.2f} seconds")
        print(f"Throughput: {len(successful_instances) / duration:.2f} requests/second")

        print(f"\nInstance Distribution:")
        print(f"{'='*60}")
        for instance, count in instance_counts.items():
            percentage = (count / len(successful_instances)) * 100
            print(f"Instance {instance}: {count} requests ({percentage:.1f}%)")

        print(f"\nLoad Balance Analysis:")
        print(f"{'='*60}")
        if len(instance_counts) == 3:
            print("✅ All 3 instances received requests")

            # Check if distribution is reasonably balanced (within 20% of expected)
            expected_per_instance = len(successful_instances) / 3
            balanced = all(
                abs(count - expected_per_instance) / expected_per_instance < 0.3
                for count in instance_counts.values()
            )

            if balanced:
                print("✅ Load balancing appears to be working well")
            else:
                print("⚠️  Load balancing may be uneven")
        else:
            print(f"❌ Only {len(instance_counts)} instances received requests (expected 3)")

        return instance_counts


async def test_direct_instance_access():
    """Test if we can access instances directly (should fail with nginx setup)"""
    print(f"\nTesting Direct Instance Access:")
    print(f"{'='*60}")

    async with httpx.AsyncClient() as client:
        for port in [8000, 8001, 8002]:
            try:
                response = await client.get(f"http://localhost:{port}/health", timeout=2.0)
                if response.status_code == 200:
                    print(f"Port {port}: ✅ Accessible")
                else:
                    print(f"Port {port}: ❌ Error {response.status_code}")
            except Exception:
                print(f"Port {port}: ❌ Not accessible (expected with nginx)")


if __name__ == "__main__":
    print("Multi-Service Emitter Load Balance Test")
    print("="*60)

    asyncio.run(test_load_balancing())
    asyncio.run(test_direct_instance_access())