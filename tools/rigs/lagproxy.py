#!/usr/bin/env python3
"""lagproxy.py LISTEN_PORT SERVER_PORT MS [JITTER_MS] -- a TCP proxy that
holds what passes for MS milliseconds each way (and up to JITTER_MS more,
by chance: SEED in the environment seeds it), in order: a server far away.
150 ms there and back is MS 75."""
import asyncio
import os
import random
import sys

pick = random.Random(int(os.environ.get("SEED", "1")))
lag = float(sys.argv[3]) / 1000
jitter = float(sys.argv[4]) / 1000 if len(sys.argv) > 4 else 0


async def pipe(r, w):
    loop = asyncio.get_running_loop()
    held = asyncio.Queue()

    async def out():
        last = 0
        try:
            while True:
                due, data = await held.get()
                due = max(due, last)        # (in order, whatever the chance)
                last = due
                wait = due - loop.time()
                if wait > 0:
                    await asyncio.sleep(wait)
                if data is None:
                    break
                w.write(data)
                await w.drain()
        except (ConnectionError, OSError):
            pass
        finally:
            w.close()

    task = asyncio.create_task(out())
    try:
        while data := await r.read(4096):
            held.put_nowait((loop.time() + lag + pick.random() * jitter, data))
    except (ConnectionError, OSError):
        pass
    held.put_nowait((loop.time() + lag, None))
    await task


async def client(r, w):
    try:
        sr, sw = await asyncio.open_connection("127.0.0.1", int(sys.argv[2]))
    except OSError:
        w.close()
        return
    await asyncio.gather(pipe(r, sw), pipe(sr, w))


async def main():
    server = await asyncio.start_server(client, "127.0.0.1", int(sys.argv[1]))
    async with server:
        await server.serve_forever()

asyncio.run(main())
