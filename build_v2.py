#!/usr/bin/env python3
"""Empacota o modulo KernelSU / DFRoot M53 Hidden Mods v2.1.0 em ZIP pronto."""
import argparse
from hashlib import sha256
from pathlib import Path
from zipfile import ZIP_DEFLATED, ZipFile, ZipInfo

ROOT = Path(__file__).resolve().parent
DIST_DIR = ROOT / "dist"

# Somente arquivos de runtime do modulo entram no ZIP.
RUNTIME_FILES = (
    ("module.prop", 0o100644),
    ("common.sh", 0o100644),
    ("config.sh", 0o100644),
    ("customize.sh", 0o100644),
    ("post-fs-data.sh", 0o100755),
    ("service.sh", 0o100755),
    ("uninstall.sh", 0o100755),
    ("ctl.sh", 0o100755),
    ("system.prop", 0o100644),
    ("skip_mount", 0o100644),
    ("README.md", 0o100644),
    ("lib/xml_patch.sh", 0o100644),
    ("collect-m53-info.sh", 0o100755),
)


def add_entry(zf: ZipFile, rel_path: str, data: bytes, mode: int) -> None:
    info = ZipInfo(rel_path)
    info.create_system = 3
    info.compress_type = ZIP_DEFLATED
    info.external_attr = mode << 16
    zf.writestr(info, data)


def parse_module_prop(prop_text: str) -> dict[str, str]:
    props: dict[str, str] = {}
    for raw in prop_text.splitlines():
        line = raw.strip()
        if not line or line.startswith("#") or "=" not in line:
            continue
        k, _, v = line.partition("=")
        props[k.strip()] = v.strip()
    return props


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument(
        "-o",
        "--output",
        type=Path,
        default=None,
        help="Caminho do ZIP de saida (padrao: dist/M53-ReHidden-Mods-<version>-KSU-DFRoot.zip)",
    )
    args = parser.parse_args()

    payloads = {}
    for rel, mode in RUNTIME_FILES:
        src = ROOT / rel
        if not src.is_file():
            raise FileNotFoundError(f"Arquivo obrigatorio ausente: {src}")
        payloads[rel] = (src.read_bytes(), mode)

    prop_text = payloads["module.prop"][0].decode("utf-8")
    props = parse_module_prop(prop_text)
    if "updateJson" in props or "updateJson=" in prop_text:
        raise ValueError("module.prop nao pode conter updateJson do modulo legado")
    for req in ("id", "name", "version"):
        if not props.get(req):
            raise ValueError(f"module.prop deve declarar {req} nao vazio")
    if not props.get("versionCode", "").isdigit():
        raise ValueError(f"module.prop deve declarar versionCode numerico (atual: {props.get('versionCode')!r})")

    sysprop_lines = [
        ln.strip()
        for ln in payloads["system.prop"][0].decode("utf-8").splitlines()
        if ln.strip() and not ln.strip().startswith("#")
    ]
    if sysprop_lines:
        raise ValueError(f"system.prop deve ficar sem overrides ativos: {sysprop_lines}")

    safe_ver = props["version"].replace("/", "_")
    out_path: Path = args.output if args.output is not None else (DIST_DIR / f"M53-ReHidden-Mods-{safe_ver}-KSU-DFRoot.zip")

    out_path.parent.mkdir(parents=True, exist_ok=True)
    if out_path.exists():
        out_path.unlink()

    with ZipFile(out_path, "w") as zf:
        for rel, (data, mode) in payloads.items():
            add_entry(zf, rel, data, mode)

    with ZipFile(out_path, "r") as zf:
        bad = zf.testzip()
        if bad is not None:
            raise ValueError(f"Entrada corrompida no ZIP: {bad}")
        names = set(zf.namelist())
        if "META-INF/com/google/android/update-binary" in names:
            raise ValueError("ZIP contem update-binary legado do Magisk!")
        for rel, (data, _) in payloads.items():
            if zf.read(rel) != data:
                raise ValueError(f"Conteudo divergente no ZIP para {rel}")

    digest = sha256(out_path.read_bytes()).hexdigest()
    print(f"ZIP gerado: {out_path}")
    print(f"Modulo:     id={props['id']} name={props['name']} version={props['version']} versionCode={props['versionCode']}")
    print(f"Tamanho:    {out_path.stat().st_size} bytes")
    print(f"SHA-256:    {digest}")


if __name__ == "__main__":
    main()
