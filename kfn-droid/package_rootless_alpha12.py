#!/usr/bin/env python3
"""Alpha12 versioned entrypoint using the same audited rootless packager."""
import package_rootless

# Keep the published Alpha11 recipe unchanged; this candidate has its own version.
package_rootless.VERSION = "0.1.0~alpha12"

if __name__ == "__main__":
    package_rootless.main()
