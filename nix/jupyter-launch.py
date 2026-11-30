"""Start ipykernel on whatever Python runs this file, with ours as a fallback."""
import os
import sys

here = os.path.dirname(os.path.abspath(__file__))
sys.path[:] = [p for p in sys.path if os.path.abspath(p or ".") != here]
sys.path.append(os.path.join(here, "site", "%d.%d" % sys.version_info[:2]))
try:
    from ipykernel import kernelapp
except ImportError as e:
    sys.exit("no ipykernel for Python %d.%d here (%s); ours covers 3.10 to 3.13" % (sys.version_info[:2] + (e,)))
kernelapp.launch_new_instance()
