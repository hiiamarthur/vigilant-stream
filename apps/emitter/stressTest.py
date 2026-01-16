import asyncio
import httpx
import time
import random

TARGET_URL = "http://localhost:80/ingest"
CONCURRENT_REQUESTS = 50
TOTAL_MESSAGES = 1000


async def send_signal(client, task_id, semaphore):
    async with semaphore:
        data = {
            "ip": f"192.168.1.{random.randint(1, 255)}",
            "risk_score": random.randint(0, 100),
        }
        try:
            response = await client.post(TARGET_URL, json=data, timeout=10.0)
            if response.status_code != 200:
                print(f"Error task {task_id}: Status {response.status_code}")
                return None
            return response.text
        except Exception as e:
            print(f"Error task {task_id}: {type(e).__name__}")
            return None


async def stress_test():
    semaphore = asyncio.Semaphore(CONCURRENT_REQUESTS)
    async with httpx.AsyncClient(limits=httpx.Limits(max_connections=100)) as client:
        start_time = time.perf_counter()
        print(f"Starting stress test with {TOTAL_MESSAGES} messages")
        print(f"Concurrent requests limit: {CONCURRENT_REQUESTS}")

        tasks = [send_signal(client, task_id, semaphore) for task_id in range(TOTAL_MESSAGES)]
        results = await asyncio.gather(*tasks)

        successful = sum(1 for r in results if r is not None)
        end_time = time.perf_counter()
        duration = end_time - start_time

        print(f"\nTest Results:")
        print(f"Successfully sent: {successful}/{TOTAL_MESSAGES} signals")
        print(f"Test duration: {duration:.2f} seconds")
        print(f"Average time per request: {duration / TOTAL_MESSAGES:.3f} seconds")
        print(f"Throughput: {successful / duration:.2f} signals/second")


if __name__ == "__main__":
    asyncio.run(stress_test())