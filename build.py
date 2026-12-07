import argparse
import hashlib
import os
import shutil
import struct
import subprocess
import sys
import tempfile
import zipfile


class BuildError(Exception):
    pass


HASHES = {
    "Items/DataAssets/Equipment/Container/DA_AmmoTin.uasset": "164a9646c9f95d9254323678b809d6f74b65736767593a19f3787f10089a7903",
    "Items/DataAssets/Equipment/Container/DA_AmmoTin.uexp": "f8b705d20e449d6d1ff12c6c2e45f2e508b4267bf66e7ac7bfa2ae8200383f5c",
    "Items/DataAssets/Equipment/Container/DA_LargeToolbox.uasset": "bcb3b403720411151796fe2d836f56dbc255af3a139d9614983b0fa70af7e146",
    "Items/DataAssets/Equipment/Container/DA_LargeToolbox.uexp": "73a5cb3412b547a95627fdbe1e758ec6a90aae3405ef56ad706bab2dbca0ef13",
    "Items/DataAssets/Equipment/Container/DA_LunchBox.uasset": "efddee9971d6c1abdbd005508034eb5e941bd9ce0ab588b7b591dd7bfe205efc",
    "Items/DataAssets/Equipment/Container/DA_LunchBox.uexp": "7b1c7da09a5174f23fe90a85ec28fb12bd5d29b1e5d4369b6db1fda6c3eaee6d",
    "Items/DataAssets/Equipment/Container/DA_MedBag.uasset": "e613cc7e2dd229f2036c4c3719a72f33e57d4c0e679a6fcd1297a3ac664d3b66",
    "Items/DataAssets/Equipment/Container/DA_MedBag.uexp": "3affb2b22bef5b4845fc4c3bbf79c1681763066070d837a9e743d1e817837dd6",
    "Items/DataAssets/Equipment/Container/DA_MilitarySecureContainer.uasset": "d38c3e0dbf258433acfe0c399a2ed9bc9fef331d89f916b3da0b524d33bce509",
    "Items/DataAssets/Equipment/Container/DA_MilitarySecureContainer.uexp": "9ff814b0ea9eed248242b9a0e9f1e71443976d0dd89d18059fd8f81bc9afc00b",
    "Items/DataAssets/Equipment/Container/DA_WeaponsCase.uasset": "9a87849f204df25952e2c3645a15f12f313e64b46089be829a51919b3510dabd",
    "Items/DataAssets/Equipment/Container/DA_WeaponsCase.uexp": "15e4e417160073f941810d025c661019de48549458d258317c83942d4d8c38c9",
    "Items/Pickups/Equipment/Container/BP_AmmoTinPickup.uasset": "e201ec153d7a48dbdac3da52d988dd0584beeb4a32ad45bf57251d4b79bad73b",
    "Items/Pickups/Equipment/Container/BP_AmmoTinPickup.uexp": "c98716bb9a6d56c16d0b7b8df9680639b11fc2f6a6ed3623a2db44a36b3e593b",
    "Items/Pickups/Equipment/Container/BP_LargeToolboxPickup.uasset": "51084448071b2ef75aaebc49347886a746771959047575656a111ef0ff5dd94c",
    "Items/Pickups/Equipment/Container/BP_LargeToolboxPickup.uexp": "478c5e04e07d0f4da1bf9461a997a6b2a893ec2b9ea118f3e0952c5ab2f296ca",
    "Items/Pickups/Equipment/Container/BP_LunchBoxPickup.uasset": "1d666991d6f93ca604c3804acf56aefb097b2c68beb739f0ec128742d91a8721",
    "Items/Pickups/Equipment/Container/BP_LunchBoxPickup.uexp": "1f7c273e0f0f61883be733cecce5ab9a7fb9b42fe828b7988e85e5872c3e7283",
    "Items/Pickups/Equipment/Container/BP_MedBagPickup.uasset": "d82e3ec40827978ff64ee0a3df9fa16f158791d541523a9ff06ae7091eea688a",
    "Items/Pickups/Equipment/Container/BP_MedBagPickup.uexp": "06d0ad6551f8ef130177bcaa8b1f84c839c8b1c66d478595ce63a75d5a4bcb50",
    "Items/Pickups/Equipment/Container/BP_MilitarySecureContainerPickup.uasset": "639d747db3b39dbd05b3377a03374bd326b85e96ba6cf72e470d8bc1605ccee4",
    "Items/Pickups/Equipment/Container/BP_MilitarySecureContainerPickup.uexp": "a2e6d9127e62ba843f35b4ad2600cdb1b7bad64aeacfccde0dc23dc1247cc839",
    "Items/Pickups/Equipment/Container/BP_WeaponsCasePickup.uasset": "5e001d636ed1d74fb609270fd36c77bfa3839788d52479279c33b0cedd7e7baa",
    "Items/Pickups/Equipment/Container/BP_WeaponsCasePickup.uexp": "73a9a415b9a4a6a9db310ee72aab96ea7b0ac56188131f0cf57ab527cb45e59b",
    "Widgets/Equipment/Container/SC_AmmoTin.uasset": "4cf51c30578650d502e69958a5a306f92fccf28f11e5a9158e1f33fd6a1d698a",
    "Widgets/Equipment/Container/SC_AmmoTin.uexp": "0e9ee6922d7a5bb82f28aa7a3a83f5971a079aa5ccfe9b415d6589bc648f39f7",
    "Widgets/Equipment/Container/SC_LargeToolbox.uasset": "65c0ece4c9842f38fb780bde6e8747dd791f620074368783e75f52450baffc24",
    "Widgets/Equipment/Container/SC_LargeToolbox.uexp": "9e5450004c68734aa6f55582a57497008290be907daa4829f8425ea756232cea",
    "Widgets/Equipment/Container/SC_LunchBox.uasset": "1bf4e9e2cba6754da78b38c6a442fa06a2167233069e1287784ca4eb81d70b35",
    "Widgets/Equipment/Container/SC_LunchBox.uexp": "b6f75b85194f72b51873de35ceb5348d224be22e701e91e3bb17d0dc7bb083cb",
    "Widgets/Equipment/Container/SC_MedicalBag.uasset": "ecbd63bf086e826962ed4dee4bc8147ac6722c99ebdd759475b6d3839d52f9f8",
    "Widgets/Equipment/Container/SC_MedicalBag.uexp": "89881d1621c33162e774c9953545dfa93021477d449bb9c6e076b5950b73bde4",
    "Widgets/Equipment/Container/SC_MilitarySecureContainer.uasset": "0459d3a39a2b8023ace7639882f9765fc22408d550a29b4226e515aa3b263c36",
    "Widgets/Equipment/Container/SC_MilitarySecureContainer.uexp": "654b2e0760f3606137669c1d95c1ae08712cfb23a3efda2aa6599f45b6e1f5ab",
    "Widgets/Equipment/Container/SC_WeaponsCase.uasset": "24bbb290ba3e24c36614a1c1fb2f2cfa81d684bed55b9d64aef74b64bf78bdfc",
    "Widgets/Equipment/Container/SC_WeaponsCase.uexp": "eff83fd2869187282abfdbbe385a108989713f2d095d20c1590e60f394ec8802",
}

PATCHES = {
    "Widgets/Equipment/Container/SC_AmmoTin.uexp": [
        ("bytes", 344, b"\x02\x08", b"\x04\x07"),
        ("i32", 353, 6, 10),
        ("insert", 357, (10).to_bytes(4, "little")),
    ],
    "Widgets/Equipment/Container/SC_LargeToolbox.uexp": [
        ("bytes", 344, b"\x02\x08", b"\x04\x07"),
        ("i32", 353, 7, 10),
        ("insert", 357, (10).to_bytes(4, "little")),
    ],
    "Items/DataAssets/Equipment/Container/DA_AmmoTin.uexp": [
        ("f64", 228, 6.0, 10.0),
        ("f64", 236, 5.0, 10.0),
    ],
    "Items/Pickups/Equipment/Container/BP_AmmoTinPickup.uexp": [
        ("i32", 147, 6, 10),
        ("i32", 151, 5, 10),
    ],
    "Items/DataAssets/Equipment/Container/DA_LargeToolbox.uexp": [
        ("f64", 234, 7.0, 10.0),
        ("f64", 242, 5.0, 10.0),
    ],
    "Items/Pickups/Equipment/Container/BP_LargeToolboxPickup.uexp": [
        ("i32", 131, 7, 10),
        ("i32", 135, 5, 10),
    ],
    "Items/DataAssets/Equipment/Container/DA_LunchBox.uexp": [
        ("f64", 216, 6.0, 10.0),
        ("f64", 224, 4.0, 10.0),
    ],
    "Items/Pickups/Equipment/Container/BP_LunchBoxPickup.uexp": [
        ("i32", 131, 6, 10),
        ("i32", 135, 4, 10),
    ],
    "Widgets/Equipment/Container/SC_LunchBox.uexp": [
        ("i32", 353, 6, 10),
        ("i32", 357, 4, 10),
    ],
    "Items/DataAssets/Equipment/Container/DA_MedBag.uexp": [
        ("f64", 219, 6.0, 10.0),
        ("f64", 227, 7.0, 10.0),
    ],
    "Items/Pickups/Equipment/Container/BP_MedBagPickup.uexp": [
        ("i32", 131, 6, 10),
        ("i32", 135, 7, 10),
    ],
    "Widgets/Equipment/Container/SC_MedicalBag.uexp": [
        ("i32", 353, 6, 10),
        ("i32", 357, 7, 10),
    ],
    "Items/DataAssets/Equipment/Container/DA_MilitarySecureContainer.uexp": [
        ("f64", 157, 6.0, 10.0),
        ("f64", 165, 3.0, 20.0),
    ],
    "Items/Pickups/Equipment/Container/BP_MilitarySecureContainerPickup.uexp": [
        ("i32", 131, 6, 10),
        ("i32", 135, 3, 20),
    ],
    "Widgets/Equipment/Container/SC_MilitarySecureContainer.uexp": [
        ("i32", 349, 6, 10),
        ("i32", 353, 3, 20),
    ],
    "Items/DataAssets/Equipment/Container/DA_WeaponsCase.uexp": [
        ("f64", 239, 4.0, 20.0),
    ],
    "Items/Pickups/Equipment/Container/BP_WeaponsCasePickup.uexp": [
        ("i32", 135, 4, 20),
    ],
    "Widgets/Equipment/Container/SC_WeaponsCase.uexp": [
        ("i32", 355, 4, 20),
    ],
    "Widgets/Equipment/Container/SC_AmmoTin.uasset": [
        ("i64", 255, 5496, 5500),
        ("i64", 3967, 104, 108),
        ("i64", 4071, 5170, 5174),
        ("i64", 4167, 5178, 5182),
        ("i64", 4263, 5192, 5196),
        ("i64", 4359, 5206, 5210),
        ("i64", 4455, 5486, 5490),
    ],
    "Widgets/Equipment/Container/SC_LargeToolbox.uasset": [
        ("i64", 260, 5054, 5058),
        ("i64", 3549, 84, 88),
        ("i64", 3653, 4728, 4732),
        ("i64", 3749, 4736, 4740),
        ("i64", 3845, 4750, 4754),
        ("i64", 3941, 4764, 4768),
        ("i64", 4037, 5044, 5048),
    ],
}

FORMATS = {"f64": "<d", "i32": "<i", "i64": "<q"}


def check_hash(name, data):
    if name not in HASHES:
        raise BuildError(f"unexpected file {name}")
    found = hashlib.sha256(data).hexdigest()
    if found != HASHES[name]:
        raise BuildError(f"{name}: sha256 {found} != expected {HASHES[name]}")


def apply_ops(name, data, ops):
    data = bytearray(data)
    for op in ops:
        if op[0] == "insert":
            _, offset, new = op
            if offset > len(data):
                raise BuildError(f"{name}: insert offset {offset} beyond {len(data)} bytes")
            data[offset:offset] = new
            continue
        kind, offset, old, new = op
        if kind != "bytes":
            old, new = (struct.pack(FORMATS[kind], v) for v in (old, new))
        found = bytes(data[offset:offset + len(old)])
        if found != old:
            raise BuildError(f"{name}: offset {offset} expected {old.hex()} found {found.hex()} ({old!r} vs {found!r})")
        data[offset:offset + len(new)] = new
    return bytes(data)


def patch_all(files):
    for name in HASHES:
        if name not in files:
            raise BuildError(f"missing file {name}")
        check_hash(name, files[name])
    return {name: apply_ops(name, files[name], PATCHES.get(name, [])) for name in HASHES}


PREFIX = "SurrounDead/Content/Inventory/"
PAK_NAME = "KranesBiggerContainers_P.pak"
MOD_NAME = "SD-KranesBiggerContainers"
MOD_DIR = os.path.join(os.path.dirname(os.path.abspath(__file__)), "mods", MOD_NAME)


DEV_PREFIXES = ("probe_", "probe-", "dev_", "dev-")


def mod_files(mod_dir):
    for root, _, names in os.walk(mod_dir):
        for name in names:
            if name not in ("selftest.lua", "probe.lua", "dev.lua") and not name.startswith(DEV_PREFIXES):
                yield os.path.relpath(os.path.join(root, name), mod_dir).replace(os.sep, "/")


def install_lua(game):
    lua = os.path.join(game, "SurrounDead", "Binaries", "Win64", "ue4ss", "Mods", MOD_NAME)
    if os.path.realpath(lua) == os.path.realpath(MOD_DIR):
        return
    for rel in mod_files(MOD_DIR):
        os.makedirs(os.path.dirname(os.path.join(lua, rel)), exist_ok=True)
        shutil.copyfile(os.path.join(MOD_DIR, rel), os.path.join(lua, rel))


def make_zip(pak, mod_dir, path):
    with zipfile.ZipFile(path, "w", zipfile.ZIP_DEFLATED) as z:
        z.write(pak, PAK_NAME)
        for rel in sorted(mod_files(mod_dir)):
            z.write(os.path.join(mod_dir, rel), MOD_NAME + "/" + rel)


def main(argv=None):
    parser = argparse.ArgumentParser()
    parser.add_argument("--game", default=os.path.expanduser("~/.local/share/Steam/steamapps/common/SurrounDead"))
    parser.add_argument("--out", default="build")
    parser.add_argument("--install", action="store_true")
    parser.add_argument("--zip", metavar="TAG")
    args = parser.parse_args(argv)
    repak = os.environ.get("REPAK", "repak")
    paks = os.path.join(args.game, "SurrounDead", "Content", "Paks")
    game_pak = os.path.join(paks, "SurrounDead-Windows.pak")
    try:
        if not os.path.isfile(game_pak):
            raise BuildError(f"game pak not found: {game_pak}")
        with tempfile.TemporaryDirectory() as work:
            src = os.path.join(work, "src")
            dst = os.path.join(work, "dst")
            include = [arg for name in HASHES for arg in ("-i", PREFIX + name)]
            subprocess.run([repak, "unpack", "-q", "-o", src, *include, game_pak], check=True)
            files = {}
            for name in HASHES:
                with open(os.path.join(src, PREFIX + name), "rb") as f:
                    files[name] = f.read()
            for name, data in patch_all(files).items():
                path = os.path.join(dst, PREFIX + name)
                os.makedirs(os.path.dirname(path), exist_ok=True)
                with open(path, "wb") as f:
                    f.write(data)
            os.makedirs(args.out, exist_ok=True)
            tmp_out = os.path.join(work, "out")
            os.makedirs(tmp_out)
            subprocess.run([repak, "pack", "-q", "--version", "V11", "--mount-point", "../../../", dst, os.path.join(tmp_out, PAK_NAME)], check=True)
            out = os.path.join(args.out, PAK_NAME)
            shutil.copyfile(os.path.join(tmp_out, PAK_NAME), out + ".tmp")
            os.replace(out + ".tmp", out)
        if args.install:
            mods = os.path.join(paks, "mods")
            os.makedirs(mods, exist_ok=True)
            shutil.copy(out, mods)
            install_lua(args.game)
        if args.zip:
            out = os.path.join(args.out, f"{MOD_NAME}-{args.zip}.zip")
            make_zip(os.path.join(args.out, PAK_NAME), MOD_DIR, out)
    except (BuildError, OSError, subprocess.CalledProcessError) as error:
        print(f"error: {error}", file=sys.stderr)
        return 1
    print(out)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
