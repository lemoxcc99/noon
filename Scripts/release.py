#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
"""Build a Noon disk image, or publish the verified image from the build job."""

import argparse
import hashlib
import json
import os
from pathlib import Path
import plistlib
import re
import shutil
import subprocess
import tempfile


def version(tag):
    number = r"(?:0|[1-9][0-9]*)"
    if not re.fullmatch(rf"v{number}\.{number}\.{number}(?:-(?:alpha|beta|rc)\.[1-9][0-9]*)?", tag):
        raise ValueError("Expected vX.Y.Z, optionally followed by -alpha.N, -beta.N or -rc.N")
    return tag[1:]


def image_path(tag):
    return Path("dist") / f"Noon-{version(tag)}-arm64.dmg"


def sha256(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()


def run(*args, **options):
    subprocess.run(args, check=True, **options)


def verify_image(dmg, short_version, build_number, mount):
    run("hdiutil", "verify", dmg)
    run("hdiutil", "attach", "-readonly", "-nobrowse", "-noautoopen", "-mountpoint", mount, dmg)
    try:
        app = mount / "Noon.app"
        run("codesign", "--verify", "--deep", "--strict", app)
        run("diff", "-qr", "build/Noon.app", app)
        run("cmp", "LICENSE", mount / "LICENSE.txt")
        if os.readlink(mount / "Applications") != "/Applications":
            raise RuntimeError("Missing Applications shortcut")
        with (app / "Contents/Info.plist").open("rb") as file:
            plist = plistlib.load(file)
        if (plist["CFBundleIdentifier"], plist["CFBundleShortVersionString"], plist["CFBundleVersion"]) != (
            "app.noon", short_version, build_number
        ):
            raise RuntimeError("Unexpected app identity or version")
        archs = subprocess.check_output(["lipo", "-archs", app / "Contents/MacOS/NoonApp"], text=True)
        if archs.strip() != "arm64":
            raise RuntimeError("Expected an Apple Silicon build")
    finally:
        run("hdiutil", "detach", mount)


def build(tag):
    short_version = version(tag).split("-")[0]
    # Build 1 was released manually. Keep a distinct build number for each new run.
    build_number = str(int(os.environ.get("GITHUB_RUN_NUMBER", "1")) + 1)
    run("./Scripts/bundle-app.sh", "--release", env=dict(
        os.environ, NOON_VERSION=short_version, NOON_BUILD_NUMBER=build_number, NOON_SIGN_IDENTITY="-"
    ))
    dmg = image_path(tag)
    dmg.parent.mkdir(exist_ok=True)
    with tempfile.TemporaryDirectory(dir=dmg.parent.resolve()) as work:
        stage = Path(work) / "stage"
        stage.mkdir()
        run("ditto", "--noqtn", "--noextattr", "build/Noon.app", stage / "Noon.app")
        shutil.copyfile("LICENSE", stage / "LICENSE.txt")
        (stage / "Applications").symlink_to("/Applications")
        image = Path(work) / dmg.name
        run("hdiutil", "create", "-volname", f"Noon {version(tag)}", "-srcfolder", stage,
            "-fs", "HFS+", "-format", "UDZO", "-imagekey", "zlib-level=9", image)
        mount = Path(work) / "mount"
        mount.mkdir()
        verify_image(image, short_version, build_number, mount)
        image.replace(dmg)
    digest = sha256(dmg)
    print(f"{dmg}  sha256:{digest}")
    if "GITHUB_OUTPUT" in os.environ:
        with open(os.environ["GITHUB_OUTPUT"], "a") as out:
            print(f"image={dmg}\nsha256={digest}", file=out)


def api(endpoint, *, method="GET", data=None, upload=None, pages=False):
    cmd = ["gh", "api", "--method", method, endpoint]
    if pages:
        cmd += ["--paginate", "--slurp"]
    if upload:
        cmd += ["--input", str(upload), "-H", "Content-Type: application/octet-stream"]
    if data is not None:
        cmd += ["--input", "-"]
    return json.loads(subprocess.check_output(cmd, input=json.dumps(data).encode() if data else None))


def check_target(repo, tag, commit):
    obj = api(f"repos/{repo}/git/ref/tags/{tag}")["object"]
    # A lightweight tag names a commit directly. Peel annotated tags first.
    while obj["type"] == "tag":
        obj = api(f"repos/{repo}/git/tags/{obj['sha']}")["object"]
    if obj["type"] != "commit" or obj["sha"] != commit:
        raise RuntimeError("The tag no longer points to the tested commit")


def release_notes(repo, tag):
    name = image_path(tag).name
    url = f"https://github.com/{repo}/releases/download/{tag}/{name}"
    return f"""## 安装

需要 Apple Silicon Mac 和 macOS 15 或更高版本。

下载 [{name}]({url})，打开磁盘映像，将 Noon 拖入「应用程序」。更新前请先退出正在运行的 Noon。

此版本使用临时签名，未经 Apple 公证。macOS 可能阻止打开下载的应用。也可按 [README](https://github.com/{repo}/blob/{tag}/README.md) 从源码构建。
"""


def check_release(release, tag, prerelease, draft, dmg, digest):
    if (release["tag_name"], release["prerelease"], release["draft"]) != (tag, prerelease, draft):
        raise RuntimeError("Unexpected release state")
    if len(release["assets"]) != 1:
        raise RuntimeError("Expected just one uploaded DMG")
    asset = release["assets"][0]
    if (asset["name"], asset["state"], asset["size"], asset["digest"]) != (
        dmg.name, "uploaded", dmg.stat().st_size, "sha256:" + digest
    ):
        raise RuntimeError("GitHub asset does not match the tested DMG")


def publish(tag, repo, commit, digest):
    dmg = image_path(tag)
    if sha256(dmg) != digest:
        raise RuntimeError("The build artifact changed in transit")
    check_target(repo, tag, commit)
    releases = f"repos/{repo}/releases"
    for page in api(f"{releases}?per_page=100", pages=True):
        for existing in page:
            if existing["tag_name"] == tag:
                if existing["draft"]:
                    raise RuntimeError("A draft already exists for this tag. Inspect it before retrying.")
                print("Already published, leaving it unchanged:", existing["html_url"])
                return

    prerelease = "-" in tag
    draft = api(releases, method="POST", data={
        "tag_name": tag, "target_commitish": commit, "name": f"Noon {version(tag)}",
        "draft": True, "prerelease": prerelease, "make_latest": "false",
        "body": release_notes(repo, tag), "generate_release_notes": True,
    })
    if not draft["draft"] or draft["tag_name"] != tag:
        raise RuntimeError("Unexpected draft")
    endpoint = f"{releases}/{draft['id']}"
    api(f"https://uploads.github.com/{endpoint}/assets?name={dmg.name}", method="POST", upload=dmg)
    check_release(api(endpoint), tag, prerelease, True, dmg, digest)
    check_target(repo, tag, commit)
    api(endpoint, method="PATCH", data={
        "draft": False, "prerelease": prerelease, "make_latest": "false" if prerelease else "legacy",
    })
    live = api(f"{releases}/tags/{tag}")
    check_release(live, tag, prerelease, False, dmg, digest)
    if live["id"] != draft["id"]:
        raise RuntimeError("Unexpected published release")
    check_target(repo, tag, commit)
    print(live["html_url"])


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("action", choices=("build", "publish"))
    parser.add_argument("tag")
    args = parser.parse_args()
    if args.action == "build":
        build(args.tag)
    else:
        env = os.environ
        if env["GITHUB_EVENT_NAME"] != "push" or env["GITHUB_REF"] != f"refs/tags/{args.tag}":
            raise SystemExit("Publication requires a matching tag push")
        publish(args.tag, env["GITHUB_REPOSITORY"], env["BUILD_COMMIT"], env["DMG_SHA256"])
