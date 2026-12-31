"""Does the window load the real extensions, and do their background pages run?   load.py ublock-origin dashlane"""
import sys; from desk import *
D = Desk({"/": "<title>page</title><h1>hello"}, [ROOT / f"ext/{x}.xpi" for x in sys.argv[1:]])
try:
    D.wait(lambda: any("running" in l for l in D.said()), 25); time.sleep(1); print(*D.said(), sep="\n"); print("--", *sorted(set(l[:260] for l in D.errors()))[:25], sep="\n")
finally: D.close()
