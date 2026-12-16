"""Build a relocatable universal runtime from pinned upstream CPython archives."""
import hashlib
from pathlib import Path
import shutil
import subprocess
import sys

LOCK = Path(__file__).with_name("runtime.sha256")
BASE = "https://github.com/astral-sh/python-build-standalone/releases/download/20261211/"
LIB = Path("lib/python3.13")
SKIP = {"site-packages", "__pycache__", "idlelib", "tkinter", "ensurepip",
        "turtledemo", "test", "venv", "config-3.13-darwin"}
EXCLUDED_MODULES = ("_tkinter.", "_test", "_xx", "xxsubtype", "_dbm.", "_gdbm.",
                    "readline.", "_curses")


def run(*args):
    subprocess.run(args, check=True)


def extract(cache):
    cache.mkdir(parents=True, exist_ok=True)
    for line in LOCK.read_text().splitlines():
        expected, name = line.split()
        archive = cache / name
        if not archive.exists():
            url = BASE + name.replace("+", "%2B")
            run("curl", "-q", "-fsSL", "--retry", "3", "--connect-timeout", "20",
                "--max-time", "240", "--proto", "=https", url, "-o", archive)
        if hashlib.sha256(archive.read_bytes()).hexdigest() != expected:
            raise ValueError(f"SHA-256 mismatch for {name}")
        print(f"Verified {name}", flush=True)
        if name.endswith(".tar.zst"):
            run("/usr/bin/tar", "-xf", archive, "python/licenses")
        else:
            arch = "arm64" if "aarch64" in name else "x86_64"
            Path(arch).mkdir()
            run("/usr/bin/tar", "-xf", archive, "-C", arch, "python/bin/python3.13",
                "python/lib/python3.13")


def bundle(runtime):
    arm = Path("arm64/python")
    intel = Path("x86_64/python")

    def universal(rel):
        dest = runtime / rel
        dest.parent.mkdir(exist_ok=True, parents=True)
        run("/usr/bin/lipo", "-create", arm / rel, intel / rel, "-output", dest)
        run("/usr/bin/lipo", dest, "-verify_arch", "arm64", "x86_64")
        dest.chmod(0o755)
        run("/usr/bin/codesign", "--force", "--sign", "-", "--timestamp=none", dest)

    universal(Path("bin/python3.13"))
    for path in sorted((arm / LIB).rglob("*")):
        rel = path.relative_to(arm)
        if path.is_symlink() or not path.is_file() or SKIP.intersection(rel.parts):
            continue
        if path.suffix == ".so":
            if not path.name.startswith(EXCLUDED_MODULES):
                universal(rel)
        elif path.suffix == ".py" or path.name == "LICENSE.txt":
            (runtime / rel).parent.mkdir(exist_ok=True, parents=True)
            shutil.copyfile(path, runtime / rel)

    shutil.copytree("python/licenses", runtime / "licenses")
    (runtime / "README.txt").write_text(
        "CPython 3.13.18 from Astral python-build-standalone, release 20261211.\n"
        "https://github.com/astral-sh/python-build-standalone/releases/tag/20261211\n"
        "Universal 2 binaries and modules combined and signed ad hoc for Perch Owl.\n"
        "Only a subset of the standard library is included. See licenses/ for\n"
        "the original license terms, including licenses for optional components.\n\n"
        + LOCK.read_text())


if __name__ == "__main__":
    extract(Path(sys.argv[1]))
    bundle(Path(sys.argv[2]))
