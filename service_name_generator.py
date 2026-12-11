import argparse
import base64
import string
import sys
import winreg


XOR_KEY = bytes([0x5A, 0x3C, 0x71, 0xAE, 0x29, 0xF4, 0x87, 0x1D, 0xC3, 0x66, 0xB2, 0x4F])
STD_B64 = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"
CUSTOM_B64 = "pZx3mK8fRvYnJs0TQlBdWoHgC6UaE1rhbcDOFiLeIMwNjy5Pu9tSAkV4zq27GX+/"


def get_first_pci_instance_id() -> str:
    base_path = r"SYSTEM\CurrentControlSet\Enum\PCI"
    with winreg.OpenKey(winreg.HKEY_LOCAL_MACHINE, base_path) as pci_root:
        vendor_name = winreg.EnumKey(pci_root, 0)
        with winreg.OpenKey(pci_root, vendor_name) as vendor_key:
            return winreg.EnumKey(vendor_key, 0)


def custom_reverse_base64(text: str) -> str:
    data = text.encode("utf-8")
    xored = bytes(b ^ XOR_KEY[i % len(XOR_KEY)] for i, b in enumerate(data))
    std_b64 = base64.b64encode(xored).decode("ascii")
    mapped = "".join(
        "=" if ch == "=" else CUSTOM_B64[STD_B64.index(ch)]
        for ch in std_b64
    )
    return mapped[::-1]


def generate_service_name(instance_id: str) -> str:
    reversed_b64 = custom_reverse_base64(instance_id)
    picked = []
    for ch in reversed_b64:
        if ch.isalnum():
            picked.append(ch.lower())
            if len(picked) == 9:
                break
    return "".join(reversed(picked))


def build_config_path(service_name: str) -> str:
    return (
        r"Computer\HKEY_LOCAL_MACHINE\SYSTEM\CurrentControlSet\Services"
        rf"\{service_name}\Config"
    )


def main() -> int:
    parser = argparse.ArgumentParser(
        description="Reproduce the driver service-name generator."
    )
    parser.add_argument(
        "--instance-id",
        help="Use a specific PCI instance id instead of reading HKLM\\SYSTEM\\CurrentControlSet\\Enum\\PCI.",
    )
    parser.add_argument(
        "--path-only",
        action="store_true",
        help="Print only the final Config path.",
    )
    args = parser.parse_args()

    instance_id = args.instance_id or get_first_pci_instance_id()
    service_name = generate_service_name(instance_id)
    config_path = build_config_path(service_name)

    if args.path_only:
        print(config_path)
        return 0

    print(f"instance_id={instance_id}")
    print(f"service_name={service_name}")
    print(f"config_path={config_path}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
