#!/bin/bash
set -euo pipefail

GITHUB_WORKSPACE="${GITHUB_WORKSPACE:-$PWD}"
export GITHUB_WORKSPACE

FINASU_URL="${FINASU_URL:-https://github.com/LyraVoid/FinaSU.git}"
FINASU_REF="${FINASU_REF:-latest}"
KERNEL_PIN="${KERNEL_PIN:-9426323c2acd0865fd565a6dd8a9f39f831cbec3}"
FINASU_EXPECTED_SIZE="${FINASU_EXPECTED_SIZE:-}"
FINASU_EXPECTED_HASH="${FINASU_EXPECTED_HASH:-}"
VER="finasu-A"

REPO_RAW="https://raw.githubusercontent.com/Albanel22/finaSU-kiev/finaSU-Grok4-Latest/patches"

echo "=== Build FinaSU ($FINASU_REF) — 4.19 + SuSFS + INLINE + preinit ==="
df -h

BOOT_GDRIVE_ID="1AhWuM99TFBEBLHHPzJSjbSh3rKx7UGis"
DTBO_GDRIVE_ID="11451aa0CCzyVtNTYOK2n6oH6E0PT-2NX"
MGR_GDRIVE_ID="1EUvWW-Q5y7OiUDuJpshVTVuR0vOZXnyq"

mkdir -p "$GITHUB_WORKSPACE/output" "$GITHUB_WORKSPACE/patches"
AUDIT="\( GITHUB_WORKSPACE/output/audit- \){VER}.txt"
SPEC="$GITHUB_WORKSPACE/output/hooks-spec.txt"
: > "$AUDIT"; : > "$SPEC"

summarize() {
    local rc=$?
    set +e
    local BL="$GITHUB_WORKSPACE/kernel_sources/build.log"
    local SUM="$GITHUB_WORKSPACE/output/build-summary.txt"
    {
        echo "=== RÉSUMÉ DU BUILD (code de sortie $rc) ==="
        echo "########## VERDICT VALIDATEUR + DIAG ##########"
        head -n 120 "$SPEC" 2>/dev/null || echo "(spec absente)"
        echo ""
        if [ -f "$BL" ]; then
            echo "########## HOOK-SITES MANQUANTS ##########"
            grep -nE "SUSFS Inline:|hook-site check" "$BL" | head -30
            echo ""
            echo "########## ERREURS DE COMPILATION ##########"
            grep -nE "error:|undefined symbol|fatal error|\*\*\*|Stop\." "$BL" | head -50
            echo ""
            echo "########## 25 DERNIÈRES LIGNES ##########"
            tail -n 25 "$BL"
        else
            echo "pas de build.log : arrêt avant compilation"
            tail -n 30 "$AUDIT" 2>/dev/null
        fi
    } > "$SUM" 2>&1
    cat "$SUM"
    [ -n "${GITHUB_STEP_SUMMARY:-}" ] && { echo '```'; cat "$SUM"; echo '```'; } >> "$GITHUB_STEP_SUMMARY"
    [ -f "$BL" ] && gzip -c "$BL" > "$GITHUB_WORKSPACE/output/build.log.gz"
    return $rc
}
trap summarize EXIT

sudo rm -rf /usr/share/dotnet /usr/local/lib/android /opt/ghc 2>/dev/null || true
sudo apt-get clean 2>/dev/null || true
sudo sed -i 's/azure.archive.ubuntu.com/archive.ubuntu.com/g' /etc/apt/sources.list 2>/dev/null || true
sudo apt-get update
sudo apt-get install -y bc bison build-essential ccache flex glibc-source libelf-dev libssl-dev \
  libncurses-dev gcc-aarch64-linux-gnu gcc-arm-linux-gnueabi clang llvm lld \
  device-tree-compiler zip unzip curl git python3 python3-pip mkbootimg cpio libclang-dev patch wget openssl
pip3 install --quiet gdown
cd "$GITHUB_WORKSPACE"

# ==================== 1. CLONAGE NOYAU ====================
git clone --filter=blob:none --no-checkout -b lineage-23.2 \
  https://github.com/LineageOS/android_kernel_motorola_sm8250.git kernel_sources
cd kernel_sources
if ! git checkout -q "$KERNEL_PIN" 2>/dev/null; then
    git fetch -q origin '+refs/heads/*:refs/remotes/origin/*'
    git checkout -q "$KERNEL_PIN" || { echo "❌ commit introuvable"; exit 1; }
fi
echo "Source figée : $(git rev-parse HEAD)" | tee -a "$AUDIT"

# ==================== 1a. PATCH SUSFS ====================
SUSFS_419_PATCH="$GITHUB_WORKSPACE/patches/susfs_patch_to_4.19.patch"
curl -fL --retry 3 "$REPO_RAW/susfs_patch_to_4.19.patch" -o "$SUSFS_419_PATCH"
echo "Patch SUSFS : $(sha256sum "$SUSFS_419_PATCH" | cut -c1-16)" | tee -a "$AUDIT"

set +e
git apply --reject --whitespace=nowarn "$SUSFS_419_PATCH" 2>&1 | tee -a "$AUDIT"
set -e
EXPECTED_REJECTS=$'fs/Makefile.rej\nfs/namespace.c.rej\nfs/proc/task_mmu.c.rej\nfs/super.c.rej\nmm/memory.c.rej'
mapfile -t SUSFS_REJECTS < <(find . -name '*.rej' -printf '%P\n' | sort)
if [ "\( {#SUSFS_REJECTS[@]}" -ne 5 ] || [ " \)(printf '%s\n' "${SUSFS_REJECTS[@]}")" != "$EXPECTED_REJECTS" ]; then
    echo "❌ Rejets SUSFS inattendus:" | tee -a "$AUDIT"
    printf '  %s\n' "${SUSFS_REJECTS[@]}" | tee -a "$AUDIT"
    exit 1
fi
for r in "${SUSFS_REJECTS[@]}"; do rm -f "$r"; done

MANUAL_SUSFS_PATCH="$GITHUB_WORKSPACE/patches/susfs_419_manual_fix.patch"
base64 -d > "$MANUAL_SUSFS_PATCH" <<'SUSFS_MANUAL_B64_EOF'
LS0tIGEvZnMvTWFrZWZpbGUKKysrIGIvZnMvTWFrZWZpbGUKQEAgLTE0LDYgKzE0LDcgQEAKIAkJ
cG5vZGUubyBzcGxpY2UubyBzeW5jLm8gdXRpbWVzLm8gZF9wYXRoLm8gXAogCQlzdGFjay5vIGZz
X3N0cnVjdC5vIHN0YXRmcy5vIGZzX3Bpbi5vIG5zZnMubyBcCiAJCWZzX3R5cGVzLm8gZnNfY29u
dGV4dC5vIGZzX3BhcnNlci5vCitvYmotJChDT05GSUdfS1NVX1NVU0ZTKSArPSBzdXNmcy5vCiAK
IGlmZXEgKCQoQ09ORklHX0JMT0NLKSx5KQogb2JqLXkgKz0JYnVmZmVyLm8gYmxvY2tfZGV2Lm8g
ZGlyZWN0LWlvLm8gbXBhZ2UubwotLS0gYS9mcy9uYW1lc3BhY2UuYworKysgYi9mcy9uYW1lc3Bh
Y2UuYwpAQCAtMzAsNiArMzAsMTQgQEAKIAogI2luY2x1ZGUgInBub2RlLmgiCiAjaW5jbHVkZSAi
aW50ZXJuYWwuaCIKKyNpZmRlZiBDT05GSUdfS1NVX1NVU0ZTCisjaW5jbHVkZSA8bGludXgvc3Vz
ZnNfZGVmLmg+CisjZW5kaWYgLy8gI2lmZGVmIENPTkZJR19LU1VfU1VTRlMKKyNpZmRlZiBDT05G
SUdfS1NVX1NVU0ZTX1NVU19NT1VOVAorZXh0ZXJuIGJvb2wgc3VzZnNfaXNfY3VycmVudF9rc3Vf
ZG9tYWluKHZvaWQpOworZXh0ZXJuIHN0cnVjdCBzdGF0aWNfa2V5X3RydWUgc3VzZnNfaXNfc2Rj
YXJkX2FuZHJvaWRfZGF0YV9ub3RfZGVjcnlwdGVkOworI2RlZmluZSBDTF9DT1BZX01OVF9OUyBC
SVQoMjUpIC8qIHVzZWQgYnkgY29weV9tbnRfbnMoKSAqLworI2VuZGlmIC8vICNpZmRlZiBDT05G
SUdfS1NVX1NVU0ZTX1NVU19NT1VOVAogCiAvKiBNYXhpbXVtIG51bWJlciBvZiBtb3VudHMgaW4g
YSBtb3VudCBuYW1lc3BhY2UgKi8KIHVuc2lnbmVkIGludCBzeXNjdGxfbW91bnRfbWF4IF9fcmVh
ZF9tb3N0bHkgPSAxMDAwMDA7CkBAIC0xMDkwLDggKzEwOTgsMTcgQEAKIAlpZiAoIWZjLT5yb290
KQogCQlyZXR1cm4gRVJSX1BUUigtRUlOVkFMKTsKIAlzYiA9IGZjLT5yb290LT5kX3NiOwotCisj
aWZkZWYgQ09ORklHX0tTVV9TVVNGU19TVVNfTU9VTlQKKwlpZiAoc3RhdGljX2JyYW5jaF91bmxp
a2VseSgmc3VzZnNfaXNfc2RjYXJkX2FuZHJvaWRfZGF0YV9ub3RfZGVjcnlwdGVkKSAmJgorCSAg
ICBzdXNmc19pc19jdXJyZW50X2tzdV9kb21haW4oKSkgeworCQltbnQgPSBzdXNmc19hbGxvY19u
b25fdW5zaGFyZV9rc3VfdmZzbW50KGZjLT5zb3VyY2UgPzogIm5vbmUiKTsKKwkJZ290byBzdXNm
c192ZnNfY3JlYXRlX21vdW50X2FsbG9jYXRlZDsKKwl9CisjZW5kaWYgLy8gI2lmZGVmIENPTkZJ
R19LU1VfU1VTRlNfU1VTX01PVU5UCiAJbW50ID0gYWxsb2NfdmZzbW50KGZjLT5zb3VyY2UgPzog
Im5vbmUiKTsKKyNpZmRlZiBDT05GSUdfS1NVX1NVU0ZTX1NVU19NT1VOVAorc3VzZnNfdmZzX2Ny
ZWF0ZV9tb3VudF9hbGxvY2F0ZWQ6CisjZW5kaWYgLy8gI2lmZGVmIENPTkZJR19LU1VfU1VTRlNf
U1VTX01PVU5UCiAJaWYgKCFtbnQpCiAJCXJldHVybiBFUlJfUFRSKC1FTk9NRU0pOwogCi0tLSBh
L2ZzL3Byb2MvdGFza19tbXUuYworKysgYi9mcy9wcm9jL3Rhc2tfbW11LmMKQEAgLTE2NzQsNyAr
MTY3NCwxNSBAQAogCQlyZXQgPSBtbWFwX3JlYWRfbG9ja19raWxsYWJsZShtbSk7CiAJCWlmIChy
ZXQpCiAJCQlnb3RvIG91dF9mcmVlOworI2lmZGVmIENPTkZJR19LU1VfU1VTRlNfU1VTX01BUAor
CQl2bWEgPSBmaW5kX3ZtYShtbSwgc3RhcnRfdmFkZHIpOworCQlpZiAodm1hICYmIHZtYS0+dm1f
ZmlsZSAmJiBTVVNGU19JU19JTk9ERV9TVVNfTUFQKGZpbGVfaW5vZGUodm1hLT52bV9maWxlKSkp
CisJCQlnb3RvIHN1c2ZzX3BhZ2VtYXBfYnlwYXNzOworI2VuZGlmIC8vICNpZmRlZiBDT05GSUdf
S1NVX1NVU0ZTX1NVU19NQVAKIAkJcmV0ID0gd2Fsa19wYWdlX3JhbmdlKHN0YXJ0X3ZhZGRyLCBl
bmQsICZwYWdlbWFwX3dhbGspOworI2lmZGVmIENPTkZJR19LU1VfU1VTRlNfU1VTX01BUAorc3Vz
ZnNfcGFnZW1hcF9ieXBhc3M6CisjZW5kaWYgLy8gI2lmZGVmIENPTkZJR19LU1VfU1VTRlNfU1VT
X01BUAogCQltbWFwX3JlYWRfdW5sb2NrKG1tKTsKIAkJc3RhcnRfdmFkZHIgPSBlbmQ7CiAKLS0t
IGEvZnMvc3VwZXIuYworKysgYi9mcy9zdXBlci5jCkBAIC0zNyw2ICszNywxMyBAQAogI2luY2x1
ZGUgPGxpbnV4L2xvY2tkZXAuaD4KICNpbmNsdWRlIDxsaW51eC91c2VyX25hbWVzcGFjZS5oPgog
I2luY2x1ZGUgPGxpbnV4L2ZzX2NvbnRleHQuaD4KKyNpZmRlZiBDT05GSUdfS1NVX1NVU0ZTCisj
aW5jbHVkZSA8bGludXgvc3VzZnNfZGVmLmg+CisjZW5kaWYgLy8gI2lmZGVmIENPTkZJR19LU1Vf
U1VTRlMKKyNpZmRlZiBDT05GSUdfS1NVX1NVU0ZTX1NVU19NT1VOVAorZXh0ZXJuIGJvb2wgc3Vz
ZnNfaXNfY3VycmVudF9rc3VfZG9tYWluKHZvaWQpOworZXh0ZXJuIHN0cnVjdCBzdGF0aWNfa2V5
X3RydWUgc3VzZnNfaXNfc2RjYXJkX2FuZHJvaWRfZGF0YV9ub3RfZGVjcnlwdGVkOworI2VuZGlm
IC8vICNpZmRlZiBDT05GSUdfS1NVX1NVU0ZTX1NVU19NT1VOVAogI2luY2x1ZGUgImludGVybmFs
LmgiCiAKIHN0YXRpYyBpbnQgdGhhd19zdXBlcl9sb2NrZWQoc3RydWN0IHN1cGVyX2Jsb2NrICpz
Yik7Ci0tLSBhL21tL21lbW9yeS5jCisrKyBiL21tL21lbW9yeS5jCkBAIC03OSw2ICs3OSw5IEBA
CiAjaW5jbHVkZSA8YXNtL3RsYi5oPgogI2luY2x1ZGUgPGFzbS90bGJmbHVzaC5oPgogI2luY2x1
ZGUgPGxpbnV4L3BndGFibGUuaD4KKyNpZmRlZiBDT05GSUdfS1NVX1NVU0ZTX1NVU19NQVAKKyNp
bmNsdWRlIDxsaW51eC9zdXNmc19kZWYuaD4KKyNlbmRpZiAvLyAjaWZkZWYgQ09ORklHX0tTVV9T
VVNGU19TVVNfTUFQCiAKICNpbmNsdWRlICJpbnRlcm5hbC5oIgogCkBAIC00NTAyLDcgKzQ1MDUs
OSBAQAogCiAJaWYgKG1tYXBfcmVhZF9sb2NrX2tpbGxhYmxlKG1tKSkKIAkJcmV0dXJuIDA7Ci0K
KyNpZmRlZiBDT05GSUdfS1NVX1NVU0ZTX1NVU19NQVAKKwl2bWEgPSBmaW5kX3ZtYShtbSwgYWRk
cik7CisjZW5kaWYgLy8gI2lmZGVmIENPTkZJR19LU1VfU1VTRlNfU1VTX01BUAogCS8qIGlnbm9y
ZSBlcnJvcnMsIGp1c3QgY2hlY2sgaG93IG11Y2ggd2FzIHN1Y2Nlc3NmdWxseSB0cmFuc2ZlcnJl
ZCAqLwogCXdoaWxlIChsZW4pIHsKIAkJaW50IGJ5dGVzLCByZXQsIG9mZnNldDsK
SUSFS_MANUAL_B64_EOF
git apply --whitespace=nowarn "$MANUAL_SUSFS_PATCH"
[ -z "$(find . -name '*.rej' -print)" ] || { echo "❌ rejets résiduels"; exit 1; }
echo "✅ Patch SUSFS appliqué" | tee -a "$AUDIT"

# CORRECTIF : mon patch manuel écrase la détection SUSFS_KERNEL_READ_NEW du hunk upstream
python3 - <<'MKEOF' 2>&1 | tee -a "$AUDIT"
p = "fs/Makefile"
c = open(p).read()
if 'SUSFS_KERNEL_READ_NEW' not in c and 'obj-$(CONFIG_KSU_SUSFS) += susfs.o' in c:
    old = 'obj-$(CONFIG_KSU_SUSFS) += susfs.o\n'
    new = (old +
      'ifeq ($(shell grep -q "ssize_t kernel_read" $(srctree)/fs/read_write.c $(srctree)/fs/exec.c 2>/dev/null; echo $$?),0)\n'
      'CFLAGS_susfs.o += -DSUSFS_KERNEL_READ_NEW\n'
      'endif\n')
    open(p,'w').write(c.replace(old, new, 1))
    print("  ✅ fs/Makefile : détection SUSFS_KERNEL_READ_NEW restaurée")
else:
    print("  ℹ️ fs/Makefile : détection déjà présente ou ligne absente")
MKEOF

# ==================== 1b. STUBS path_mount/path_umount ====================
if ! grep -q "finasu_stub_path_mount_419" fs/namespace.c; then
cat >> fs/namespace.c <<'NS419'

/* === finasu_stub_path_mount_419 : API 5.9 absente de 4.19 === */
#include <linux/version.h>
#if LINUX_VERSION_CODE < KERNEL_VERSION(5, 9, 0)
int path_umount(struct path *path, int flags) { return 0; }
int path_mount(const char *dev_name, struct path *path, unsigned long flags, void *data) { return 0; }
#endif
NS419
fi
echo "✅ Stubs path_mount/path_umount" | tee -a "$AUDIT"

# ==================== 2. INTÉGRATION FinaSU (AVANT les hooks !) ====================
echo "=== Intégration FinaSU ==="
rm -rf drivers/kernelsu FinaSU 2>/dev/null || true
git clone "$FINASU_URL" FinaSU
git -C FinaSU fetch --tags --force 2>/dev/null || true

if [ "$FINASU_REF" = "latest" ] || [ -z "$FINASU_REF" ]; then
    RESOLVED="$(git -C FinaSU tag -l 'v*' --sort=-v:refname | head -1 || true)"
    [ -z "\( RESOLVED" ] && RESOLVED=" \)(git -C FinaSU describe --tags --abbrev=0 2>/dev/null || true)"
    [ -z "$RESOLVED" ] && RESOLVED="master"
    FINASU_REF="$RESOLVED"
    echo "✅ FinaSU résolu (latest) : $FINASU_REF" | tee -a "$AUDIT"
fi

set +e
git -C FinaSU checkout -q "$FINASU_REF"
CO_RC=$?
[ \( CO_RC -ne 0 ] && git -C FinaSU checkout -q master && CO_RC= \)?
[ \( CO_RC -ne 0 ] && git -C FinaSU checkout -q main && CO_RC= \)?
set -e
[ $CO_RC -eq 0 ] || { echo "❌ checkout FinaSU impossible"; exit 1; }

FINASU_COMMIT="$(git -C FinaSU rev-parse HEAD)"
FINASU_DESC="$(git -C FinaSU describe --tags --always)"
echo "FinaSU effectif : $FINASU_DESC ($FINASU_COMMIT)" | tee -a "$AUDIT"
{
  echo "FINASU_REF=$FINASU_REF"
  echo "FINASU_COMMIT=$FINASU_COMMIT"
  echo "FINASU_DESC=$FINASU_DESC"
  echo "DATE=$(date -u +%Y-%m-%dT%H:%M:%SZ)"
} | tee "$GITHUB_WORKSPACE/output/finasu.lock" | tee -a "$AUDIT"
[ -f FinaSU/kernel/setup.sh ] && bash FinaSU/kernel/setup.sh --dir "$PWD/FinaSU"
if [ ! -e drivers/kernelsu ]; then
    ln -sfn ../FinaSU/kernel drivers/kernelsu
    grep -q "kernelsu" drivers/Makefile || printf '\nobj-$(CONFIG_KSU) += kernelsu/\n' >> drivers/Makefile
    grep -q 'drivers/kernelsu/Kconfig' drivers/Kconfig || sed -i '/endmenu/i source "drivers/kernelsu/Kconfig"' drivers/Kconfig
fi
[ -e drivers/kernelsu ] || { echo "❌ drivers/kernelsu absent"; exit 1; }
KSU_DIR="drivers/kernelsu"
KSU_REPO_ROOT="$GITHUB_WORKSPACE/kernel_sources/FinaSU"
echo "✅ FinaSU intégré (drivers/kernelsu existe → les gardes du script de hooks fonctionneront)" | tee -a "$AUDIT"

# ==================== 2g. HOOKS INLINE ====================
HOOK_SH="$GITHUB_WORKSPACE/patches/susfs_inline_hook_patches.sh"
curl -fL --retry 3 "$REPO_RAW/susfs_inline_hook_patches.sh" -o "$HOOK_SH" || \
curl -fL --retry 3 "$REPO_RAW/susfs_inline_hook_patches" -o "$HOOK_SH" || true
if [ ! -s "$HOOK_SH" ] || ! grep -q "ksu_handle_execveat" "$HOOK_SH"; then
    echo "❌ script de hooks inline absent/invalide"; exit 1
fi
sed -i '/^    security\/selinux\/hooks\.c$/d' "$HOOK_SH"
echo "=== Application des hooks inline ===" | tee -a "$AUDIT"
set +e; bash "$HOOK_SH" 2>&1 | tee -a "$AUDIT"; set -e

grep -q "ksu_handle_execveat_sucompat" fs/exec.c || { echo "❌ fs/exec.c non patché"; exit 1; }
grep -q "ksu_handle_setresuid" kernel/sys.c   || { echo "❌ kernel/sys.c non patché"; exit 1; }
echo "✅ hooks exec + setresuid appliqués" | tee -a "$AUDIT"

sed -i 's/extern __attribute__((cold)) int ksu_handle_sys_read(unsigned int fd);/extern __attribute__((cold)) void ksu_handle_sys_read(unsigned int fd);/' fs/read_write.c

# Contenu de syscall_hook_patches.sh : informatif, NON exécuté (risque de noms rejetés)
set +e
{
  echo "### syscall_hook_patches.sh (NON exécuté — contenu pour analyse) ###"
  curl -fL --retry 2 "$REPO_RAW/syscall_hook_patches.sh" 2>/dev/null | head -60 || echo "(absent)"
} > "$SPEC" 2>&1
set -e

# ==================== 3. SIGNATURE MANAGER ====================
MGR_APK="$GITHUB_WORKSPACE/patches/manager.apk"
[ -f "\( MGR_APK" ] || gdown "https://drive.google.com/uc?id= \){MGR_GDRIVE_ID}" -O "$MGR_APK" 2>&1 || true
if [ -z "$FINASU_EXPECTED_SIZE" ] && [ -f "$MGR_APK" ]; then
    SIG_OUT=$(python3 - "$MGR_APK" <<'PYEOF' || true
import hashlib, struct, sys
data = open(sys.argv[1],'rb').read()
e = data.rfind(b'PK\x05\x06')
if e < 0: sys.exit(2)
cd_off = struct.unpack_from('<I', data, e+16)[0]
if data[cd_off-16:cd_off] != b'APK Sig Block 42': sys.exit(3)
blk = struct.unpack_from('<Q', data, cd_off-24)[0]
pos = cd_off-blk; end = cd_off-24; cert=None
while pos < end and cert is None:
    plen = struct.unpack_from('<Q', data, pos)[0]
    pid  = struct.unpack_from('<I', data, pos+8)[0]
    if pid in (0x7109871a, 0xf05368c0):
        p = pos+24
        dg = struct.unpack_from('<I', data, p)[0]; p += 4+dg+4
        cl = struct.unpack_from('<I', data, p)[0]; p += 4
        cert = data[p:p+cl]
    pos += 8+plen
if cert is None: sys.exit(4)
print("0x%x" % len(cert)); print(hashlib.sha256(cert).hexdigest())
PYEOF
)
    [ -n "\( SIG_OUT" ] && FINASU_EXPECTED_SIZE= \)(echo "\( SIG_OUT"|sed -n 1p) && FINASU_EXPECTED_HASH= \)(echo "$SIG_OUT"|sed -n 2p)
fi
SIG_ARGS=""
if [ -n "$FINASU_EXPECTED_SIZE" ] && [ -n "$FINASU_EXPECTED_HASH" ]; then
    SIG_ARGS="KSU_EXPECTED_SIZE=$FINASU_EXPECTED_SIZE KSU_EXPECTED_HASH=$FINASU_EXPECTED_HASH"
    echo "✅ Signature manager OK" | tee -a "$AUDIT"
fi

{
  echo "MGR_GDRIVE_ID=$MGR_GDRIVE_ID"
  echo "MGR_SIZE=${FINASU_EXPECTED_SIZE:-}"
  echo "MGR_HASH=${FINASU_EXPECTED_HASH:-}"
} >> "$GITHUB_WORKSPACE/output/finasu.lock"
echo "Lock manager → finasu.lock" | tee -a "$AUDIT"

# ==================== 3h. RETRAIT 'static' (O_CLOEXEC PRÉSERVÉ) ====================
for f in security/selinux/ss/services.c security/selinux/hooks.c; do
  [ -f "$f" ] || continue
  sed -i 's/static int security_context_to_sid_core/int security_context_to_sid_core/' "$f" 2>/dev/null || true
done

# ==================== 4. PORTAGE 4.19 (Python) ====================
python3 - <<'FIXEOF'
import os, re

KS = "drivers/kernelsu"
KR = "."

def read(p):
    with open(p, encoding="utf-8", errors="replace") as f: return f.read()
def write(p, c):
    with open(p, "w", encoding="utf-8") as f: f.write(c)

total = 0

# FIX 12 : selinux_hide.c
p = os.path.join(KS,"feature/selinux_hide.c")
if os.path.isfile(p):
    c=read(p); o=c
    compat=("/* ==== Compat 4.19 ==== */\n#include <linux/version.h>\n"
      "#if LINUX_VERSION_CODE < KERNEL_VERSION(5, 10, 0)\n"
      "#define KSU_SELINUX_HIDE_BACKUP 0\nstruct selinux_policy *backup_sepolicy;\n"
      "#define symtab_search(s,name) hashtab_search(&(s)->table, name)\n"
      "#define ksu_status_lock()   mutex_lock(&selinux_state.ss->status_lock)\n"
      "#define ksu_status_unlock() mutex_unlock(&selinux_state.ss->status_lock)\n"
      "#define ksu_status_page     (selinux_state.ss->status_page)\n#else\n"
      "#define KSU_SELINUX_HIDE_BACKUP 1\n"
      "#define ksu_status_lock()   mutex_lock(&selinux_state.status_lock)\n"
      "#define ksu_status_unlock() mutex_unlock(&selinux_state.status_lock)\n"
      "#define ksu_status_page     (selinux_state.status_page)\n#endif\n\n")
    if 'KSU_SELINUX_HIDE_BACKUP' not in c:
        c=c.replace('static DEFINE_MUTEX(selinux_hide_mutex);', compat+'static DEFINE_MUTEX(selinux_hide_mutex);',1)
    c=c.replace('mutex_lock(&selinux_state.status_lock);','ksu_status_lock();')
    c=c.replace('mutex_unlock(&selinux_state.status_lock);','ksu_status_unlock();')
    c=c.replace('selinux_state.status_page','ksu_status_page')
    od="void ksu_selinux_hide_drop_backup_if_unused()\n{\n    mutex_lock(&selinux_hide_mutex);"
    nd="void ksu_selinux_hide_drop_backup_if_unused()\n{\n#if KSU_SELINUX_HIDE_BACKUP\n    mutex_lock(&selinux_hide_mutex);"
    if od in c and nd not in c: c=c.replace(od,nd,1)
    ot="    mutex_unlock(&selinux_hide_mutex);\n}\n\n/*\n * Caveat:  Mutates scontext."
    nt="    mutex_unlock(&selinux_hide_mutex);\n#endif\n}\n\n#if KSU_SELINUX_HIDE_BACKUP\n/*\n * Caveat:  Mutates scontext."
    if ot in c and nt not in c: c=c.replace(ot,nt,1)
    stub=("\n#else\n\nstatic int security_context_to_sid_with_policy(struct selinux_policy *p, const char *s, u32 sl,\n"
      "    u32 *sid, u32 dsid, gfp_t g, u32 *osid, int *orc)\n{\n    if (osid) *osid = SECSID_NULL;\n"
      "    if (orc) *orc = -EOPNOTSUPP;\n    return -EOPNOTSUPP;\n}\n\n"
      "static int security_sid_to_context_with_policy(struct selinux_policy *p, u32 sid, char **s, u32 *sl)\n"
      "{\n    if (s) *s = NULL;\n    *sl = 0;\n    return -EOPNOTSUPP;\n}\n\n"
      "static void security_compute_av_user_with_policy(struct selinux_policy *p, u32 ssid, u32 tsid, u16 tc, struct av_decision *avd)\n"
      "{\n    avd->allowed = 0; avd->auditallow = 0; avd->auditdeny = 0xffffffff; avd->seqno = 0; avd->flags = 0;\n}\n"
      "#endif /* KSU_SELINUX_HIDE_BACKUP */\n")
    if 'KSU_SELINUX_HIDE_BACKUP' in c and 'ksu_status_lock();' in c and not c.rstrip().endswith('#endif /* KSU_SELINUX_HIDE_BACKUP */'):
        c=c.rstrip('\n')+'\n'+stub
    if c!=o: write(p,c); total+=1; print("  ✅ selinux_hide.c 4.19")

# ===== FIX 13 : INJECTION DES 2 HOOKS PREINIT =====
p = os.path.join(KR,"fs/exec.c")
if os.path.isfile(p):
    c = read(p); o = c
    if 'ksu_setup_preinit_file' not in c:
        sig = None
        for s in ['static int __do_execve_file(int fd, struct filename *filename,',
                  'static int do_execveat_common(int fd, struct filename *filename,']:
            if s in c: sig = s; break
        if sig:
            ext=('#ifdef CONFIG_KSU_SUSFS\n'
                 'extern int ksu_setup_preinit_file(struct filename **filename_ptr, struct user_arg_ptr *argv_user);\n'
                 'extern int ksu_preinit_handle_post_execveat(int *fd, struct filename **filename_ptr, void *argv_user,\n'
                 '\t\t\t\t\t  void *envp_user, int *flags, int *retval, int *preinit_fd);\n'
                 '#endif\n')
            start = c.index(sig)
            c = c[:start] + ext + c[start:]
            bstart = c.index(sig)
            i = c.index('{', bstart); depth = 0; bend = -1
            while i < len(c):
                if c[i]=='{': depth+=1
                elif c[i]=='}':
                    depth-=1
                    if depth==0: bend=i; break
                i+=1
            if bend > 0:
                body = c[bstart:bend+1]
                if 'bool is_su_session = false;' in body:
                    body = body.replace('bool is_su_session = false;',
                                        'bool is_su_session = false;\n\tint preinit_fd = 0;',1)
                else:
                    body = body.replace('\tint retval;', '\tint retval;\n#ifdef CONFIG_KSU_SUSFS\n\tint preinit_fd = 0;\n#endif',1)
                if 'orig_flow:\n#endif' in body:
                    body = body.replace('orig_flow:\n#endif',
                        'orig_flow:\n#endif\n#ifdef CONFIG_KSU_SUSFS\n'
                        '\tpreinit_fd = ksu_setup_preinit_file(&filename, &argv);\n#endif',1)
                put = '\tif (filename)\n\t\tputname(filename);'
                post=('#ifdef CONFIG_KSU_SUSFS\n'
                      '\tif (unlikely(preinit_fd > 0))\n'
                      '\t\t(void)ksu_preinit_handle_post_execveat(&fd, &filename, (void *)&argv,\n'
                      '\t\t\t\t(void *)&envp, &flags, &retval, &preinit_fd);\n#endif\n')
                n = body.count(put)
                body = body.replace(put, post + put)
                c = c[:bstart] + body + c[bend+1:]
                write(p,c); total+=1
                print(f"  ✅ fs/exec.c : preinit injecté (setup + {n} sites post-exec)")
            else:
                print("  ❌ fs/exec.c : corps de fonction non délimité")
        else:
            print("  ❌ fs/exec.c : signature execve introuvable")
    else:
        print("  ℹ️ fs/exec.c : preinit déjà présent")

print(f"  ✅ portage 4.19 : {total} fichier(s)")
FIXEOF

# --- Golden : security_context_to_sid_live → API selinux_state (4.19) ---
HIDE="$KSU_DIR/feature/selinux_hide.c"
if [ -f "$HIDE" ] && grep -q "security_context_to_sid_live" "$HIDE"; then
  python3 - "$HIDE" <<'PY'
import sys, re
p = sys.argv[1]
c = open(p, encoding="utf-8", errors="replace").read()

c = re.sub(
    r"\n/\* KSU_SID_LIVE_DEFINED_419[\s\S]*?\Z",
    "\n",
    c,
)

pat = re.compile(
    r"(static int security_context_to_sid_live\s*\(\s*const char \*scontext,\s*u32 scontext_len,\s*u32 \*sid\s*\)\s*\{)",
    re.M,
)
m = pat.search(c)
if m and "KSU_SID_LIVE_BODY_GUARDED" not in c:
    i = m.end() - 1
    depth = 0
    end = -1
    while i < len(c):
        if c[i] == "{":
            depth += 1
        elif c[i] == "}":
            depth -= 1
            if depth == 0:
                end = i
                break
        i += 1
    if end > 0:
        body = c[m.start():end + 1]
        if "&selinux_state" not in body[:300]:
            guarded = (
                "/* KSU_SID_LIVE_BODY_GUARDED */\n"
                "#if LINUX_VERSION_CODE >= KERNEL_VERSION(5, 10, 0)\n"
                + body
                + "\n#endif /* >= 5.10 security_context_to_sid_live */\n"
            )
            c = c[:m.start()] + guarded + c[end + 1:]

if "KSU_SID_LIVE_DEFINED_419" not in c:
    c = c.rstrip() + """

/* KSU_SID_LIVE_DEFINED_419 — 4.19 : security_context_to_sid(state, ...) */
#include <linux/version.h>
#if LINUX_VERSION_CODE < KERNEL_VERSION(5, 10, 0)
#ifndef KSU_SID_LIVE_DEFINED_419
#define KSU_SID_LIVE_DEFINED_419
static int security_context_to_sid_live(const char *scontext, u32 scontext_len, u32 *sid)
{
	return security_context_to_sid(&selinux_state, scontext, scontext_len, sid, GFP_KERNEL);
}
#endif
#endif
"""

open(p, "w", encoding="utf-8").write(c)
print("  ✅ selinux_hide.c : live → security_context_to_sid(&selinux_state, ...)")
PY
fi

# ==================== 5. CONFIG ====================
export ARCH=arm64 SUBARCH=arm64
export CROSS_COMPILE=aarch64-linux-gnu- CROSS_COMPILE_ARM32=arm-linux-gnueabi-
cat > "$GITHUB_WORKSPACE/clang-wrap" <<'W'
#!/bin/bash
args=()
for a in "$@"; do case "$a" in -Wno-cast-function-type-strict|-Wcast-function-type-strict) ;; *) args+=("$a") ;; esac; done
exec clang -Wno-unknown-warning-option "${args[@]}" -Wno-unknown-warning-option
W
chmod +x "$GITHUB_WORKSPACE/clang-wrap"
CC_ARGS="CC=$GITHUB_WORKSPACE/clang-wrap"

mkdir -p out
make O=out LLVM=1 $CC_ARGS CROSS_COMPILE=$CROSS_COMPILE CROSS_COMPILE_ARM32=$CROSS_COMPILE_ARM32 vendor/lito-perf_defconfig
cd out
for o in KSU KSU_HOOK_SUSFS_INLINE KSU_DEBUG KSU_SUSFS KSU_SUSFS_SUS_PATH KSU_SUSFS_SUS_MOUNT \
         KSU_SUSFS_SUS_KSTAT KSU_SUSFS_SPOOF_UNAME KSU_SUSFS_ENABLE_LOG KSU_SUSFS_HIDE_KSU_SUSFS_SYMBOLS \
         KSU_SUSFS_SPOOF_CMDLINE_OR_BOOTCONFIG KSU_SUSFS_OPEN_REDIRECT KSU_SUSFS_SUS_MAP \
         KSU_SUSFS_PRIORITY_UID_FILTER KPROBES HAVE_KPROBES KRETPROBES KALLSYMS KALLSYMS_ALL \
         EXT4_FS HEADERS_INSTALL THREAD_INFO_IN_TASK FTRACE FTRACE_SYSCALLS SECCOMP SECCOMP_FILTER \
         COMPAT COMPAT_32BIT_TIME ; do
    ../scripts/config --set-val CONFIG_$o y
done
../scripts/config --set-val CONFIG_KSU_HOOK_TRACEPOINT n
cd ..
make O=out LLVM=1 $CC_ARGS CROSS_COMPILE=$CROSS_COMPILE CROSS_COMPILE_ARM32=$CROSS_COMPILE_ARM32 olddefconfig 2>&1 | tail -3
grep -E "^CONFIG_KSU" out/.config | tee -a "$AUDIT"
grep -q "^CONFIG_KSU=y" out/.config || { echo "❌ KSU off"; exit 1; }
grep -q "^CONFIG_KSU_HOOK_SUSFS_INLINE=y" out/.config || { echo "❌ INLINE off"; exit 1; }
make O=out LLVM=1 $CC_ARGS CROSS_COMPILE=$CROSS_COMPILE CROSS_COMPILE_ARM32=$CROSS_COMPILE_ARM32 headers_install 2>&1 | tail -2
[ -f out/usr/include/linux/unistd.h ] && echo "✅ UAPI headers OK (preinit actif)" | tee -a "$AUDIT"

# 4.19 n'a pas include/uapi/linux/mount.h (ajouté en 5.2).
if [ ! -f out/usr/include/linux/mount.h ]; then
cat > out/usr/include/linux/mount.h <<'MNTSHIM'
#ifndef _LINUX_MOUNT_H
#define _LINUX_MOUNT_H
/* Shim 4.19 : les drapeaux MS_* vivent dans linux/fs.h avant 5.2 */
#include <linux/fs.h>
#endif
MNTSHIM
echo "✅ shim out/usr/include/linux/mount.h créé" | tee -a "$AUDIT"
fi

set +e
{
  echo "### nolibc/sys/mount.h ###"
  cat FinaSU/kernel/preinit/runner/nolibc/sys/mount.h 2>/dev/null | head -40
  echo "### headers UAPI linux/ disponibles (mount / fs) ###"
  ls -la out/usr/include/linux/mount.h out/usr/include/linux/fs.h 2>/dev/null
} >> "$SPEC" 2>&1
set -e

# ==================== 6. MOTOROLA ====================
sed -i 's/if (!check_version(/if (0 \&\& !check_version(/g' kernel/module.c
printf "\n#include <linux/notifier.h>\n#include <linux/module.h>\nstatic BLOCKING_NOTIFIER_HEAD(motorola_panel_notifier_list);\nint panel_register_notifier(struct notifier_block *nb){return blocking_notifier_chain_register(&motorola_panel_notifier_list,nb);}\nEXPORT_SYMBOL(panel_register_notifier);\nint panel_unregister_notifier(struct notifier_block *nb){return blocking_notifier_chain_unregister(&motorola_panel_notifier_list,nb);}\nEXPORT_SYMBOL(panel_unregister_notifier);\nvoid touch_set_state(int s){return;}\nEXPORT_SYMBOL(touch_set_state);\n" >> techpack/display/msm/msm_drv.c

# ==================== 7. COMPILATION ====================
set +eo pipefail
make O=out LLVM=1 $CC_ARGS CROSS_COMPILE=$CROSS_COMPILE CROSS_COMPILE_ARM32=$CROSS_COMPILE_ARM32 \
  KCFLAGS="-Wno-unused-variable -Wno-declaration-after-statement" KSU_REQUIRE_PREINIT=1 $SIG_ARGS \
  -k -j$(nproc) Image 2>&1 | tee build.log
RC=${PIPESTATUS[0]}
set -eo pipefail
[ "$RC" -eq 0 ] && [ -f out/arch/arm64/boot/Image ] || { echo "❌ BUILD FAILED"; exit 1; }
echo "✅ Compilation réussie"
sha256sum out/arch/arm64/boot/Image | cut -d' ' -f1 > /tmp/khash.txt
cp out/arch/arm64/boot/Image "\( GITHUB_WORKSPACE/output/Image- \){VER}"
grep -E " (ksu_handle_|ksu_preinit|ksu_sucompat)" out/System.map | head -20 | tee -a "$AUDIT"

# ==================== 8. KSUD (STRICT FinaSU uniquement) ====================
cd "$GITHUB_WORKSPACE"
if [ -f "$KSU_REPO_ROOT/userspace/ksud/Cargo.toml" ]; then
    KSUD_DIR="$KSU_REPO_ROOT/userspace/ksud"
    KSUD_ROOT="$KSU_REPO_ROOT"
    echo "✅ Utilisation STRICTE du ksud FinaSU (aucun fallback KernelSU-Next)" | tee -a "$AUDIT"
else
    echo "❌ userspace/ksud de FinaSU introuvable — arrêt forcé (pas de fallback)"
    exit 1
fi

curl --proto '=https' --tlsv1.2 -sSf https://sh.rustup.rs | sh -s -- -y
source "$HOME/.cargo/env"
rustup toolchain install nightly; rustup default nightly; rustup target add aarch64-linux-android
wget -q https://dl.google.com/android/repository/android-ndk-r26d-linux.zip; unzip -q android-ndk-r26d-linux.zip
NDK="$GITHUB_WORKSPACE/android-ndk-r26d/toolchains/llvm/prebuilt/linux-x86_64"
cd "$KSUD_DIR"; mkdir -p .cargo
cat > .cargo/config.toml <<EOF
[target.aarch64-linux-android]
linker = "$NDK/bin/aarch64-linux-android26-clang"
[env]
CC_aarch64_linux_android = "$NDK/bin/aarch64-linux-android26-clang"
CXX_aarch64_linux_android = "$NDK/bin/aarch64-linux-android26-clang++"
AR_aarch64_linux_android = "$NDK/bin/llvm-ar"
BINDGEN_EXTRA_CLANG_ARGS_aarch64_linux_android = "--sysroot=$NDK/sysroot -I$NDK/sysroot/usr/include/aarch64-linux-android"
EOF
export CARGO_NET_GIT_FETCH_WITH_CLI=true
cargo +nightly build --release --target aarch64-linux-android
cp "$(find "$KSUD_ROOT" -type f -path '*aarch64-linux-android/release/ksud' | head -1)" "$GITHUB_WORKSPACE/ksud"
chmod 755 "$GITHUB_WORKSPACE/ksud"
cd "$GITHUB_WORKSPACE"

# ==================== 9. REPACK ====================
gdown "https://drive.google.com/uc?id=${BOOT_GDRIVE_ID}" -O boot-stock.img 2>&1 || true
[ -f boot-stock.img ] && [ "$(stat -c%s boot-stock.img)" -gt 50000000 ] || { echo "❌ boot invalide"; exit 1; }
mkdir -p repack; cp boot-stock.img repack/boot.img
wget -q https://github.com/topjohnwu/Magisk/releases/download/v27.0/Magisk-v27.0.apk -O Magisk.apk
unzip -q Magisk.apk lib/x86_64/libmagiskboot.so
mv lib/x86_64/libmagiskboot.so repack/magiskboot; chmod +x repack/magiskboot; rm -rf Magisk.apk lib
cd repack
set +e; ./magiskboot unpack boot.img; set -e
cp "$GITHUB_WORKSPACE/kernel_sources/out/arch/arm64/boot/Image" kernel
./magiskboot cpio ramdisk.cpio "mkdir 0755 data" "mkdir 0755 data/adb" "mkdir 0755 data/adb/ksud" \
    "add 0755 data/adb/ksud/ksud $GITHUB_WORKSPACE/ksud"
cp "$GITHUB_WORKSPACE/ksud" ./local_su; chmod 755 ./local_su
./magiskboot cpio ramdisk.cpio "mkdir 0755 system" "mkdir 0755 system/bin" "add 06755 system/bin/su ./local_su"
rm -f ./local_su
./magiskboot repack boot.img new-boot.img
mv new-boot.img ../final_boot.img; cd ..
cp final_boot.img "output/FinaSU-A-${VER}-boot.img"
cp "$GITHUB_WORKSPACE/ksud" output/ksud 2>/dev/null || true
echo "=== BUILD TERMINÉ ${VER} ==="
ls -lh output/
