### AnyKernel3 Ramdisk Mod Script
## OnePlus Ace 2V (PHP110) / Nord 3 (vitamin) — LineageOS Droidspaces Kernel
##
## SAFETY GUARANTEES (MediaTek MT6983):
## - Targets ONLY the A/B `boot` partition (Header v4, 64MB, Image.gz).
## - Preserves the existing LineageOS Generic Ramdisk AND mt6983.dtb in-place.
## - NEVER touches `dtbo` (OEM-signed 0x58881688; modifying hardbricks LK).
## - NEVER touches `vendor_boot` (Lineage Recovery lives there).
## - NEVER references `init_boot` (physically absent on MT6983).

### AnyKernel setup
properties() { '
kernel.string=Ace2V-LineageOS-Droidspaces-5.10
do.devicecheck=0
do.check_boot_version=0
do.modules=0
do.systemless=1
do.cleanup=1
do.cleanuponabort=0
device.name1=vitamin
device.name2=OP556FL1
device.name3=PHP110
device.name4=CPH2491
device.name5=CPH2493
supported.versions=14 - 17
supported.patchlevels=
supported.vendorpatchlevels=
'; } # end properties

### AnyKernel install
# MT6983 (vitamin) has NO init_boot partition; kernel Image.gz lives in boot.
BLOCK=boot;
IS_SLOT_DEVICE=1;
RAMDISK_COMPRESSION=auto;
PATCH_VBMETA_FLAG=auto;

# import functions/variables and setup patching - see for reference (DO NOT REMOVE)
. tools/ak3-core.sh;

# Safety guard: refuse to run if someone mistakenly bundled dtbo.img
if [ -f "$home/dtbo.img" ] || [ -f "$home/dtbo" ]; then
  abort "SAFETY ABORT: dtbo must NEVER be flashed on OnePlus MT6983 (LK hardbrick risk)!";
fi;

# Verify our compressed kernel image is present
if [ ! -f "$home/Image.gz" ]; then
  abort "Missing Image.gz in AnyKernel3 archive!";
fi;

# Unpack existing boot_<slot>, replace ONLY Image.gz, preserve LineageOS ramdisk & dtb
split_boot;
flash_boot;
## end boot install
