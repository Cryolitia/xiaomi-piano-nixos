"""Adapt the pinned Piano BSP to Nix store paths without running device code."""

import argparse
import importlib.util
from pathlib import Path
import shutil
import sys


def load_module(name, path):
    spec = importlib.util.spec_from_file_location(name, path)
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


class ScriptInstaller:
    """Apply the same path substitutions to every installed runtime script."""

    def __init__(self, args):
        self.output = Path(args.output)
        self.libexec = self.output / "libexec/piano"
        self.share = self.output / "share/piano"
        self.libexec.mkdir(parents=True, exist_ok=True)
        self.share.mkdir(parents=True, exist_ok=True)

        self.interpreters = {
            "#!/usr/bin/python3": "#!" + args.python,
            "#!/usr/bin/env python3": "#!" + args.python,
            "#!/bin/sh": "#!" + args.shell,
        }
        self.replacements = (
            ("/usr/lib/piano", str(self.libexec)),
            ("/usr/share/piano", str(self.share)),
        )

    def write(self, name, text):
        interpreter, newline, body = text.partition("\n")
        if interpreter not in self.interpreters:
            raise ValueError(f"{name}: unsupported script interpreter {interpreter!r}")
        text = self.interpreters[interpreter] + newline + body

        for original, replacement in self.replacements:
            text = text.replace(original, replacement)

        target = self.libexec / name
        target.write_text(text)
        target.chmod(0o755)


def install_runtime_scripts(source, installer, with_pen):
    if with_pen:
        installer.write(
            "pen-control",
            (source / "linux/bsp/common/usr/lib/piano/pen-control.py").read_text(),
        )
    installer.write(
        "usb-network",
        (source / "linux/bsp/common/usr/lib/piano/usb-network").read_text(),
    )


def install_shared_resources(source, installer, with_pen):
    helpers = runtime_helpers(source)
    for target, calibration in helpers.PEN_CALIBRATION_PATHS.items():
        destination = installer.output / target.removeprefix("usr/")
        destination.parent.mkdir(parents=True, exist_ok=True)
        shutil.copyfile(source / calibration, destination)

    if with_pen:
        radio = installer.share / "pen/p81c-radio.json"
        radio.parent.mkdir()
        shutil.copyfile(
            source / "linux/bsp/common/usr/share/piano/pen/p81c-radio.json", radio
        )
    common = source / "linux/bsp/common"
    for directory in ("alsa", "wireplumber"):
        shutil.copytree(
            common / "usr/share" / directory,
            installer.output / "share" / directory,
            dirs_exist_ok=True,
        )
    shutil.copytree(
        common / "etc/wireplumber/wireplumber.conf.d",
        installer.output / "share/wireplumber/wireplumber.conf.d",
        dirs_exist_ok=True,
    )


def runtime_helpers(source):
    sys.path.insert(0, str(source / "tools"))
    return load_module("piano_helpers", source / "tools/build_piano_runtime_helpers.py")


def prepare_source(source, debian, macros, speaker_acdb, speaker_dax):
    calibration = {"speaker_acdb": speaker_acdb}
    if speaker_dax is not None:
        calibration["speaker_dax"] = speaker_dax
    runtime_helpers(source).build_topology(
        debian, macros, Path.cwd() / "firmware", **calibration
    )


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    commands = parser.add_subparsers(dest="command", required=True)
    prepare = commands.add_parser("prepare", help="build audio topology")
    prepare.add_argument("sunuefi", type=Path)
    prepare.add_argument("debian", type=Path)
    prepare.add_argument("macros", type=Path)
    prepare.add_argument("speaker_acdb", type=Path)
    prepare.add_argument("speaker_dax", type=Path, nargs="?")
    install = commands.add_parser("install", help="install runtime scripts and data")

    for name in ("sunuefi", "output", "shell", "python"):
        install.add_argument("--" + name, required=True)

    install.add_argument("--with-pen", action="store_true")

    args = parser.parse_args()

    if args.command == "prepare":
        prepare_source(
            args.sunuefi, args.debian, args.macros, args.speaker_acdb, args.speaker_dax
        )
    else:
        installer = ScriptInstaller(args)
        source = Path(args.sunuefi)
        install_runtime_scripts(source, installer, args.with_pen)
        install_shared_resources(source, installer, args.with_pen)


if __name__ == "__main__":
    main()
