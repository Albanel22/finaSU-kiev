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
MGR_GDRIVE_ID="1T4UVpBSsKDkSGRCbe002yFeFUspy8QPF"

mkdir -p "$GITHUB_WORKSPACE/output" "$GITHUB_WORKSPACE/patches"
AUDIT="$GITHUB_WORKSPACE/output/audit-${VER}.txt"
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
if [ "${#SUSFS_REJECTS[@]}" -ne 5 ] || [ "$(printf '%s\n' "${SUSFS_REJECTS[@]}")" != "$EXPECTED_REJECTS" ]; then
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

# ==================== 1b. BACKPORT path_umount ====================
cat >> fs/namespace.c <<'NS419'

/* finasu_path_umount_419 */
int path_umount(struct path *path, int flags)
{
	struct mount *mnt = real_mount(path->mnt);
	int ret = -EINVAL;

	if (flags & ~(MNT_FORCE | MNT_DETACH | MNT_EXPIRE | UMOUNT_NOFOLLOW))
		goto out;
	ret = -EPERM;
	if (!may_mount())
		goto out;
	ret = -EINVAL;
	if (path->dentry != path->mnt->mnt_root || !check_mnt(mnt) ||
	    (mnt->mnt.mnt_flags & MNT_LOCKED))
		goto out;
	ret = -EPERM;
	if ((flags & MNT_FORCE) && !capable(CAP_SYS_ADMIN))
		goto out;
	ret = do_umount(mnt, flags);
out:
	dput(path->dentry);
	mntput_no_expire(mnt);
	return ret;
}

/* non porté : échec explicite au lieu d'un faux succès */
int path_mount(const char *dev_name, struct path *path, unsigned long flags, void *data)
{
	return -ENOSYS;
}
NS419
echo "✅ path_umount backporté" | tee -a "$AUDIT"

# ==================== 2. INTÉGRATION FinaSU (AVANT les hooks !) ====================
echo "=== Intégration FinaSU ==="
rm -rf drivers/kernelsu FinaSU 2>/dev/null || true
git clone "$FINASU_URL" FinaSU
git -C FinaSU fetch --tags --force 2>/dev/null || true
git -C FinaSU fetch origin master:refs/remotes/origin/master 2>/dev/null || true

if [ "$FINASU_REF" = "latest" ] || [ -z "$FINASU_REF" ]; then
    # 1) tag de la release GitHub la plus récente (source de vérité)
    RESOLVED="$(curl -fsSL https://api.github.com/repos/LyraVoid/FinaSU/releases/latest 2>/dev/null | python3 -c 'import sys,json; print(json.load(sys.stdin).get("tag_name",""))' 2>/dev/null || true)"
    # 2) fallback : plus grand tag v* local après fetch
    if [ -z "$RESOLVED" ]; then
        git -C FinaSU fetch --tags --force 2>/dev/null || true
        RESOLVED="$(git -C FinaSU tag -l 'v*' --sort=-v:refname | head -1 || true)"
    fi
    [ -z "$RESOLVED" ] && RESOLVED="$(git -C FinaSU describe --tags --abbrev=0 2>/dev/null || true)"
    [ -z "$RESOLVED" ] && RESOLVED="master"
    FINASU_REF="$RESOLVED"
    echo "✅ FinaSU résolu (latest) : $FINASU_REF" | tee -a "$AUDIT"
fi

set +e
git -C FinaSU checkout -q "$FINASU_REF"
CO_RC=$?
[ $CO_RC -ne 0 ] && git -C FinaSU checkout -q master && CO_RC=$?
[ $CO_RC -ne 0 ] && git -C FinaSU checkout -q main && CO_RC=$?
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
[ -f "$MGR_APK" ] || gdown "https://drive.google.com/uc?id=${MGR_GDRIVE_ID}" -O "$MGR_APK" 2>&1 || true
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
    [ -n "$SIG_OUT" ] && FINASU_EXPECTED_SIZE=$(echo "$SIG_OUT"|sed -n 1p) && FINASU_EXPECTED_HASH=$(echo "$SIG_OUT"|sed -n 2p)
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
for f in security/selinux/ss/status.c security/selinux/selinuxfs.c security/selinux/status.c; do
    [ -f "$f" ] || continue
    sed -i -E 's/^static[[:space:]]+(struct page[[:space:]]*\*[[:space:]]*selinux_status_page)/\1/' "$f"
    sed -i -E 's/^static[[:space:]]+(DEFINE_MUTEX\(selinux_status_lock\))/\1/' "$f"
done
[ -f security/selinux/ss/services.c ] && sed -i 's/^static DEFINE_RWLOCK(policy_rwlock)/DEFINE_RWLOCK(policy_rwlock)/' security/selinux/ss/services.c

# O_CLOEXEC est valide sur 4.19 (get_unused_fd_flags / anon_inode_getfile inchangés
# depuis 3.x). Le stripping provoquait une fuite du FD preinit vers zygote, puis
# l'abort "Not allowlisted (8)" dans nativeForkSystemServer. NE PAS Y TOUCHER.

# Filet de sécurité : si un build précédent a déjà altéré les sources, on restaure.
grep -rl "get_unused_fd_flags(0)" "$KSU_DIR/" 2>/dev/null | while read -r f; do
    sed -i 's/get_unused_fd_flags(0)/get_unused_fd_flags(O_CLOEXEC)/g' "$f"
done || true

# Vérification dure : plus aucun O_CLOEXEC ne doit avoir disparu
{
  echo "=== Contrôle O_CLOEXEC dans FinaSU ==="
  grep -rn "get_unused_fd_flags" "$KSU_DIR/" 2>/dev/null | head -20
  echo "--- anon_inode_getfile ---"
  grep -rn "anon_inode_getfile" "$KSU_DIR/" 2>/dev/null | head -20
} | tee -a "$AUDIT"

# ==================== 4a. rules.c dual-path ====================
cat > "$KSU_DIR/selinux/rules.c" << 'RULESEOF'
#include "linux/rcupdate.h"
#include "security.h"
#include <linux/uaccess.h>
#include <linux/types.h>
#include <linux/version.h>
#include <linux/lockdep.h>
#include <linux/slab.h>
#include <linux/string.h>
#include "uapi/selinux.h"
#include "klog.h"
#include "selinux.h"
#include "sepolicy.h"
#include "ss/services.h"
#include "ss/policydb.h"
#include "linux/lsm_audit.h"
#include "xfrm.h"

#define ALL NULL
#define KSU_SEPOLICY_MAX_BATCH_SIZE (8U * 1024U * 1024U)
#define KSU_SEPOLICY_MAX_ARGS 5

struct sepol_data { u32 cmd; u32 subcmd; };
struct sepol_batch_cursor { const u8 *cur; const u8 *end; };

static size_t sepol_remaining(const struct sepol_batch_cursor *c) { return (size_t)(c->end - c->cur); }
static int sepol_read_cmd_header(struct sepol_batch_cursor *c, struct sepol_data *h) {
    if (sepol_remaining(c) < sizeof(*h)) return -EINVAL;
    memcpy(h, c->cur, sizeof(*h)); c->cur += sizeof(*h); return 0;
}
static int sepol_read_string(struct sepol_batch_cursor *c, const char **out) {
    u32 len; const char *s;
    if (sepol_remaining(c) < sizeof(len)) return -EINVAL;
    memcpy(&len, c->cur, sizeof(len)); c->cur += sizeof(len);
    if (len >= sepol_remaining(c)) return -EINVAL;
    s = (const char *)c->cur;
    if (memchr(s, '\0', len) != NULL || s[len] != '\0') return -EINVAL;
    c->cur += len + 1;
    if (len == 0) { *out = ALL; return 0; }
    *out = s; return 0;
}
static int sepol_require_not_all(const char *v, const char *n) {
    if (v != ALL) return 0; pr_err("sepol: %s cannot be ALL.\n", n); return -EINVAL;
}
static int sepol_expected_argc(u32 cmd) {
    switch (cmd) {
    case KSU_SEPOLICY_CMD_NORMAL_PERM: return 4;
    case KSU_SEPOLICY_CMD_XPERM: return 5;
    case KSU_SEPOLICY_CMD_TYPE_STATE: return 1;
    case KSU_SEPOLICY_CMD_TYPE: case KSU_SEPOLICY_CMD_TYPE_ATTR: return 2;
    case KSU_SEPOLICY_CMD_ATTR: return 1;
    case KSU_SEPOLICY_CMD_TYPE_TRANSITION: return 5;
    case KSU_SEPOLICY_CMD_TYPE_CHANGE: return 4;
    case KSU_SEPOLICY_CMD_GENFSCON: return 3;
    default: return -EINVAL;
    }
}
static int apply_one_sepolicy_cmd(struct policydb *db, const struct sepol_data *h, const char **a) {
    bool ok = false; int ret;
    switch (h->cmd) {
    case KSU_SEPOLICY_CMD_NORMAL_PERM:
        if (h->subcmd == KSU_SEPOLICY_SUBCMD_NORMAL_PERM_ALLOW) ok = ksu_allow(db,a[0],a[1],a[2],a[3]);
        else if (h->subcmd == KSU_SEPOLICY_SUBCMD_NORMAL_PERM_DENY) ok = ksu_deny(db,a[0],a[1],a[2],a[3]);
        else if (h->subcmd == KSU_SEPOLICY_SUBCMD_NORMAL_PERM_AUDITALLOW) ok = ksu_auditallow(db,a[0],a[1],a[2],a[3]);
        else if (h->subcmd == KSU_SEPOLICY_SUBCMD_NORMAL_PERM_DONTAUDIT) ok = ksu_dontaudit(db,a[0],a[1],a[2],a[3]);
        return ok ? 0 : -EINVAL;
    case KSU_SEPOLICY_CMD_XPERM:
        ret = sepol_require_not_all(a[3],"operation"); if (ret<0) return ret;
        ret = sepol_require_not_all(a[4],"perm_set"); if (ret<0) return ret;
        if (h->subcmd == KSU_SEPOLICY_SUBCMD_XPERM_ALLOW) ok = ksu_allowxperm(db,a[0],a[1],a[2],a[4]);
        else if (h->subcmd == KSU_SEPOLICY_SUBCMD_XPERM_AUDITALLOW) ok = ksu_auditallowxperm(db,a[0],a[1],a[2],a[4]);
        else if (h->subcmd == KSU_SEPOLICY_SUBCMD_XPERM_DONTAUDIT) ok = ksu_dontauditxperm(db,a[0],a[1],a[2],a[4]);
        return ok ? 0 : -EINVAL;
    case KSU_SEPOLICY_CMD_TYPE_STATE:
        ret = sepol_require_not_all(a[0],"type"); if (ret<0) return ret;
        if (h->subcmd == KSU_SEPOLICY_SUBCMD_TYPE_STATE_PERMISSIVE) ok = ksu_permissive(db,a[0]);
        else if (h->subcmd == KSU_SEPOLICY_SUBCMD_TYPE_STATE_ENFORCE) ok = ksu_enforce(db,a[0]);
        return ok ? 0 : -EINVAL;
    case KSU_SEPOLICY_CMD_TYPE: case KSU_SEPOLICY_CMD_TYPE_ATTR:
        ret = sepol_require_not_all(a[0],"type"); if (ret<0) return ret;
        ret = sepol_require_not_all(a[1],"attribute"); if (ret<0) return ret;
        ok = (h->cmd == KSU_SEPOLICY_CMD_TYPE) ? ksu_type(db,a[0],a[1]) : ksu_typeattribute(db,a[0],a[1]);
        return ok ? 0 : -EINVAL;
    case KSU_SEPOLICY_CMD_ATTR:
        ret = sepol_require_not_all(a[0],"attribute"); if (ret<0) return ret;
        return ksu_attribute(db,a[0]) ? 0 : -EINVAL;
    case KSU_SEPOLICY_CMD_TYPE_TRANSITION:
        ret = sepol_require_not_all(a[0],"src"); if (ret<0) return ret;
        ret = sepol_require_not_all(a[1],"tgt"); if (ret<0) return ret;
        ret = sepol_require_not_all(a[2],"cls"); if (ret<0) return ret;
        ret = sepol_require_not_all(a[3],"default_type"); if (ret<0) return ret;
        return ksu_type_transition(db,a[0],a[1],a[2],a[3],a[4]) ? 0 : -EINVAL;
    case KSU_SEPOLICY_CMD_TYPE_CHANGE:
        ret = sepol_require_not_all(a[0],"src"); if (ret<0) return ret;
        ret = sepol_require_not_all(a[1],"tgt"); if (ret<0) return ret;
        ret = sepol_require_not_all(a[2],"cls"); if (ret<0) return ret;
        ret = sepol_require_not_all(a[3],"default_type"); if (ret<0) return ret;
        if (h->subcmd == KSU_SEPOLICY_SUBCMD_TYPE_CHANGE_CHANGE) ok = ksu_type_change(db,a[0],a[1],a[2],a[3]);
        else if (h->subcmd == KSU_SEPOLICY_SUBCMD_TYPE_CHANGE_MEMBER) ok = ksu_type_member(db,a[0],a[1],a[2],a[3]);
        return ok ? 0 : -EINVAL;
    case KSU_SEPOLICY_CMD_GENFSCON:
        ret = sepol_require_not_all(a[0],"name"); if (ret<0) return ret;
        ret = sepol_require_not_all(a[1],"path"); if (ret<0) return ret;
        ret = sepol_require_not_all(a[2],"context"); if (ret<0) return ret;
        return ksu_genfscon(db,a[0],a[1],a[2]) ? 0 : -EINVAL;
    default: return -EINVAL;
    }
}

#if LINUX_VERSION_CODE < KERNEL_VERSION(5, 10, 0)
extern int avc_ss_reset(struct selinux_avc *avc, u32 seqno);
#define KSU_DB419     (&selinux_state.ss->policydb)
#define KSU_LOCK419   write_lock(&selinux_state.ss->policy_rwlock)
#define KSU_UNLOCK419 write_unlock(&selinux_state.ss->policy_rwlock)

static void reset_avc_cache_419(void) {
    if (selinux_state.avc) avc_ss_reset(selinux_state.avc, 0);
    selnl_notify_policyload(0);
    selinux_xfrm_notify_policyload();
}

void apply_kernelsu_rules(void) {
    struct policydb *db;
    KSU_LOCK419; db = KSU_DB419;
    ksu_type(db, KERNEL_SU_DOMAIN, "domain");
    ksu_permissive(db, KERNEL_SU_DOMAIN);
    ksu_typeattribute(db, KERNEL_SU_DOMAIN, "mlstrustedsubject");
    ksu_typeattribute(db, KERNEL_SU_DOMAIN, "netdomain");
    ksu_typeattribute(db, KERNEL_SU_DOMAIN, "bluetoothdomain");
    ksu_type(db, KERNEL_SU_FILE, "file_type");
    ksu_typeattribute(db, KERNEL_SU_FILE, "mlstrustedobject");
    ksu_allow(db, "domain", KERNEL_SU_FILE, ALL, ALL);
    ksu_allow(db, KERNEL_SU_DOMAIN, ALL, ALL, ALL);
    if (db->policyvers >= POLICYDB_VERSION_XPERMS_IOCTL) {
        ksu_allowxperm(db, KERNEL_SU_DOMAIN, ALL, "blk_file", ALL);
        ksu_allowxperm(db, KERNEL_SU_DOMAIN, ALL, "fifo_file", ALL);
        ksu_allowxperm(db, KERNEL_SU_DOMAIN, ALL, "chr_file", ALL);
        ksu_allowxperm(db, KERNEL_SU_DOMAIN, ALL, "file", ALL);
    }
    ksu_allow(db, "init", KERNEL_SU_DOMAIN, ALL, ALL);
    ksu_allow(db, "servicemanager", KERNEL_SU_DOMAIN, "dir", "search");
    ksu_allow(db, "servicemanager", KERNEL_SU_DOMAIN, "dir", "read");
    ksu_allow(db, "servicemanager", KERNEL_SU_DOMAIN, "file", "open");
    ksu_allow(db, "servicemanager", KERNEL_SU_DOMAIN, "file", "read");
    ksu_allow(db, "servicemanager", KERNEL_SU_DOMAIN, "process", "getattr");
    ksu_allow(db, "domain", KERNEL_SU_DOMAIN, "process", "sigchld");
    ksu_allow(db, "logd", KERNEL_SU_DOMAIN, "dir", "search");
    ksu_allow(db, "logd", KERNEL_SU_DOMAIN, "file", "read");
    ksu_allow(db, "logd", KERNEL_SU_DOMAIN, "file", "open");
    ksu_allow(db, "logd", KERNEL_SU_DOMAIN, "file", "getattr");
    ksu_allow(db, "domain", KERNEL_SU_DOMAIN, "fd", "use");
    ksu_allow(db, "domain", KERNEL_SU_DOMAIN, "fifo_file", "write");
    ksu_allow(db, "domain", KERNEL_SU_DOMAIN, "fifo_file", "read");
    ksu_allow(db, "domain", KERNEL_SU_DOMAIN, "fifo_file", "open");
    ksu_allow(db, "domain", KERNEL_SU_DOMAIN, "fifo_file", "getattr");
    ksu_allow(db, "domain", KERNEL_SU_DOMAIN, "unix_stream_socket", "read");
    ksu_allow(db, "domain", KERNEL_SU_DOMAIN, "unix_stream_socket", "write");
    ksu_allow(db, "domain", KERNEL_SU_DOMAIN, "unix_stream_socket", "connectto");
    ksu_allow(db, "domain", KERNEL_SU_DOMAIN, "unix_stream_socket", "getopt");
    ksu_allow(db, "domain", KERNEL_SU_DOMAIN, "unix_stream_socket", "getattr");
    ksu_allow(db, "domain", KERNEL_SU_DOMAIN, "memfd_file", "execute");
    ksu_allow(db, "domain", KERNEL_SU_DOMAIN, "memfd_file", "getattr");
    ksu_allow(db, "domain", KERNEL_SU_DOMAIN, "memfd_file", "map");
    ksu_allow(db, "domain", KERNEL_SU_DOMAIN, "memfd_file", "read");
    ksu_allow(db, "domain", KERNEL_SU_DOMAIN, "memfd_file", "write");
    ksu_allow(db, "hwservicemanager", KERNEL_SU_DOMAIN, "dir", "search");
    ksu_allow(db, "hwservicemanager", KERNEL_SU_DOMAIN, "file", "read");
    ksu_allow(db, "hwservicemanager", KERNEL_SU_DOMAIN, "file", "open");
    ksu_allow(db, "hwservicemanager", KERNEL_SU_DOMAIN, "process", "getattr");
    ksu_allow(db, "domain", KERNEL_SU_DOMAIN, "binder", ALL);
    ksu_allow(db, "system_server", KERNEL_SU_DOMAIN, "process", "getpgid");
    ksu_allow(db, "system_server", KERNEL_SU_DOMAIN, "process", "sigkill");
#ifdef CONFIG_KSU_SUSFS
    ksu_allow(db, "zygote", "labeledfs", "filesystem", "unmount");
#endif
    KSU_UNLOCK419;
    reset_avc_cache_419();
#ifdef CONFIG_KSU_SUSFS
    susfs_set_batch_sid();
#endif
    pr_info("KernelSU rules applied (4.19 path)\n");
}

int handle_sepolicy(void __user *user_data, u64 data_len) {
    struct sepol_batch_cursor cur; u8 *payload; int ret, n_ok; u32 idx;
    if (!user_data || !data_len) return -EINVAL;
    if (data_len > KSU_SEPOLICY_MAX_BATCH_SIZE) return -E2BIG;
    payload = kvmalloc((size_t)data_len, GFP_KERNEL);
    if (!payload) return -ENOMEM;
    if (copy_from_user(payload, user_data, (size_t)data_len)) { ret = -EFAULT; goto out_free; }
    KSU_LOCK419;
    cur.cur = payload; cur.end = payload + (size_t)data_len;
    ret = 0; n_ok = 0; idx = 0;
    while (cur.cur < cur.end) {
        struct sepol_data h; const char *a[KSU_SEPOLICY_MAX_ARGS] = {0};
        int argc; u32 i;
        ret = sepol_read_cmd_header(&cur, &h); if (ret < 0) break;
        argc = sepol_expected_argc(h.cmd);
        if (argc < 0 || argc > KSU_SEPOLICY_MAX_ARGS) { ret = -EINVAL; break; }
        for (i = 0; i < (u32)argc; i++) { ret = sepol_read_string(&cur, &a[i]); if (ret < 0) break; }
        if (ret < 0) break;
        ret = apply_one_sepolicy_cmd(KSU_DB419, &h, a);
        if (ret == 0) n_ok++;
        idx++;
    }
    KSU_UNLOCK419; reset_avc_cache_419();
#ifdef CONFIG_KSU_SUSFS
    susfs_set_batch_sid();
#endif
    ret = n_ok;
out_free: kvfree(payload); return ret;
}
#else
struct selinux_policy *backup_sepolicy;
#define SELINUX_POLICY_INSTEAD_SELINUX_SS
#if (LINUX_VERSION_CODE >= KERNEL_VERSION(6, 4, 0))
extern int avc_ss_reset(u32 seqno);
#else
extern int avc_ss_reset(struct selinux_avc *avc, u32 seqno);
#endif
static void reset_avc_cache(u32 seqno) {
#if (LINUX_VERSION_CODE >= KERNEL_VERSION(6, 4, 0))
    avc_ss_reset(seqno); selnl_notify_policyload(seqno); selinux_status_update_policyload(seqno);
#else
    avc_ss_reset(selinux_state.avc, seqno); selnl_notify_policyload(seqno);
    selinux_status_update_policyload(&selinux_state, seqno);
#endif
    selinux_xfrm_notify_policyload();
}
void apply_kernelsu_rules(void) {
    struct selinux_policy *pol, *old_pol; struct policydb *db;
    mutex_lock(&selinux_state.policy_mutex);
    old_pol = rcu_dereference_protected(selinux_state.policy, lockdep_is_held(&selinux_state.policy_mutex));
    pol = ksu_dup_sepolicy(old_pol);
    if (IS_ERR(pol)) goto out_unlock;
    db = &pol->policydb;
    pol->latest_granting = old_pol->latest_granting + 1;
    ksu_type(db, KERNEL_SU_DOMAIN, "domain"); ksu_permissive(db, KERNEL_SU_DOMAIN);
    ksu_typeattribute(db, KERNEL_SU_DOMAIN, "mlstrustedsubject");
    ksu_allow(db, KERNEL_SU_DOMAIN, ALL, ALL, ALL);
    rcu_assign_pointer(selinux_state.policy, pol); synchronize_rcu(); ksu_destroy_sepolicy(old_pol);
    reset_avc_cache(pol->latest_granting);
#ifdef CONFIG_KSU_SUSFS
    susfs_set_batch_sid();
#endif
out_unlock: mutex_unlock(&selinux_state.policy_mutex);
}
int handle_sepolicy(void __user *user_data, u64 data_len) { (void)user_data; (void)data_len; return -EOPNOTSUPP; }
#endif
RULESEOF
echo "✅ rules.c dual-path" | tee -a "$AUDIT"

# ==================== 4b. FIX 4.19 + INJECTION PREINIT ====================
python3 - "$GITHUB_WORKSPACE" <<'FIXEOF' 2>&1 | tee -a "$AUDIT"
import os, sys, re
GW = sys.argv[1]
KR = os.path.join(GW, "kernel_sources")
KS = os.path.join(KR, "FinaSU", "kernel")
total = 0
def read(p):
    with open(p, encoding='utf-8', errors='replace') as f: return f.read()
def write(p, c):
    with open(p, 'w', encoding='utf-8') as f: f.write(c)
def inc(c, i):
    if i in c: return c
    L = c.split('\n'); last = -1
    for n, l in enumerate(L):
        if l.lstrip().startswith('#include'): last = n
    if last >= 0:
        L.insert(last+1, '#include '+i); return '\n'.join(L)
    return '#include '+i+'\n'+c

# FIX 2 : MODULE_IMPORT_NS
for dp, dn, fn in os.walk(KS):
    for f in fn:
        if not f.endswith(('.c','.h')): continue
        p = os.path.join(dp,f); c = read(p)
        if 'MODULE_IMPORT_NS' not in c: continue
        out=[]; ch=False
        for l in c.split('\n'):
            s=l.strip()
            if s.startswith('MODULE_IMPORT_NS(') and s.endswith(');'):
                if not out or out[-1].strip() != '#ifdef MODULE_IMPORT_NS':
                    out += ['#ifdef MODULE_IMPORT_NS', l, '#endif']; ch=True; continue
            out.append(l)
        if ch: write(p,'\n'.join(out)); total+=1; print("  ✅ MODULE_IMPORT_NS:", os.path.basename(p))

# FIX 3 : file_wrapper.c
p = os.path.join(KS,"infra/file_wrapper.c")
if os.path.isfile(p):
    c = read(p); o = c
    for old,new in [
      ('    p->ops.iopoll = fp->f_op->iopoll ? ksu_wrapper_iopoll : NULL;',
       '#if LINUX_VERSION_CODE >= KERNEL_VERSION(5, 0, 0)\n    p->ops.iopoll = fp->f_op->iopoll ? ksu_wrapper_iopoll : NULL;\n#endif'),
      ('    p->ops.remap_file_range = fp->f_op->remap_file_range ? ksu_wrapper_remap_file_range : NULL;',
       '#if LINUX_VERSION_CODE >= KERNEL_VERSION(5, 0, 0)\n    p->ops.remap_file_range = fp->f_op->remap_file_range ? ksu_wrapper_remap_file_range : NULL;\n#endif')]:
        if old in c and new not in c: c = c.replace(old,new,1)
    old='#if LINUX_VERSION_CODE >= KERNEL_VERSION(6, 1, 0)\nstatic int ksu_wrapper_iopoll(struct kiocb *kiocb, struct io_comp_batch *icb, unsigned int v)'
    new='#if LINUX_VERSION_CODE >= KERNEL_VERSION(5, 0, 0)\n'+old
    if old in c and new not in c: c=c.replace(old,new,1)
    old='    return orig->f_op->iopoll(kiocb, spin);\n}\n#endif'
    new='    return orig->f_op->iopoll(kiocb, spin);\n}\n#endif\n#endif /* 5.0.0 */'
    if old in c and '#endif\n#endif /* 5.0.0 */' not in c: c=c.replace(old,new,1)
    old='static loff_t ksu_wrapper_remap_file_range(struct file *file_in, loff_t pos_in, struct file *file_out, loff_t pos_out,\n                                           loff_t len, unsigned int remap_flags)\n{'
    if old in c: c=c.replace(old,'#if LINUX_VERSION_CODE >= KERNEL_VERSION(5, 0, 0)\n'+old,1)
    old='        return orig->f_op->remap_file_range(orig, pos_in, file_out, pos_out, len, remap_flags);\n    }\n}\n'
    if old in c and '#endif /* 5.0.0 */\n\nstatic int ksu_wrapper_fadvise' not in c:
        c=c.replace(old, old+'#endif /* 5.0.0 */\n',1)
    if c!=o: write(p,c); total+=1; print("  ✅ file_wrapper.c guards")

# FIX 4 : seccomp_cache.c
p = os.path.join(KS,"infra/seccomp_cache.c")
if os.path.isfile(p):
    c = read(p)
    if 'SECCOMP_ARCH_NATIVE_NR' in c and 'KSU_SECCOMP_COMPAT' not in c:
        blk='\n#ifndef KSU_SECCOMP_COMPAT\n#define KSU_SECCOMP_COMPAT 1\n#ifndef SECCOMP_ARCH_NATIVE_NR\n#ifdef CONFIG_COMPAT\n#define SECCOMP_ARCH_NATIVE_NR 2\n#else\n#define SECCOMP_ARCH_NATIVE_NR 1\n#endif\n#endif\n#endif\n'
        L=c.split('\n'); last=-1
        for n,l in enumerate(L):
            if l.lstrip().startswith('#include'): last=n
        if last>=0:
            L.insert(last+1, blk); write(p,'\n'.join(L)); total+=1; print("  ✅ seccomp_cache.c")

# FIX 5 : su_mount_ns.c
p = os.path.join(KS,"infra/su_mount_ns.c")
if os.path.isfile(p):
    c = read(p)
    if '#include <uapi/linux/mount.h>' in c and 'KSU_MOUNT_HDR_COMPAT' not in c:
        c = c.replace('#include <uapi/linux/mount.h>',
          '#include <linux/version.h>\n#if LINUX_VERSION_CODE >= KERNEL_VERSION(5, 2, 0)\n#include <uapi/linux/mount.h>\n#else\n#include <linux/mount.h>\n#endif\n#define KSU_MOUNT_HDR_COMPAT 1')
        write(p,c); total+=1; print("  ✅ su_mount_ns.c header")

# FIX 6 : pkg_observer.c
p = os.path.join(KS,"manager/pkg_observer.c")
if os.path.isfile(p):
    c = read(p)
    if 'KSU_PKG_OBSERVER_419' not in c:
        new_c = r'''// SPDX-License-Identifier: GPL-2.0
// KSU_PKG_OBSERVER_419
#include <linux/module.h>
#include <linux/fs.h>
#include <linux/namei.h>
#include <linux/fsnotify_backend.h>
#include <linux/sched.h>
#include <linux/slab.h>
#include <linux/rculist.h>
#include <linux/task_work.h>
#include <linux/version.h>
#ifdef CONFIG_KSU_SUSFS
#include <linux/susfs.h>
#include <linux/susfs_def.h>
#endif
#include "klog.h"
#include "manager/throne_tracker.h"
#define MASK_SYSTEM (FS_CREATE | FS_MOVE | FS_EVENT_ON_CHILD)
#ifndef TWA_RESUME
#define TWA_RESUME 0
#endif
struct watch_dir { const char *path; u32 mask; struct path kpath; struct inode *inode; struct fsnotify_mark *mark; };
static struct fsnotify_group *g;
static void ksu_track_throne_tw_func(struct callback_head *cb) {
    kfree(cb); if (current->flags & PF_EXITING) return; track_throne(false);
#if defined(CONFIG_KSU_SUSFS) && defined(CONFIG_KSU_SUSFS_PRIORITY_UID_FILTER) && defined(CMD_SUSFS_SET_PRIORITY_UID_FILTER)
    susfs_parse_priority_app_strings();
#endif
}
static void ksu_defer_track_throne(void) {
    struct callback_head *cb;
    if (!(current->flags & PF_KTHREAD)) {
        cb = kzalloc(sizeof(*cb), GFP_KERNEL);
        if (cb) { cb->func = ksu_track_throne_tw_func; if (!task_work_add(current, cb, TWA_RESUME)) return; kfree(cb); }
    }
    track_throne(false);
}
static void ksu_maybe_track(void) { pr_info("packages.list detected\n"); ksu_defer_track_throne(); }
#if LINUX_VERSION_CODE >= KERNEL_VERSION(5, 9, 0)
static int ksu_handle_inode_event(struct fsnotify_mark *mark, u32 mask, struct inode *inode, struct inode *dir, const struct qstr *fn, u32 cookie) {
    if (!fn || (mask & FS_ISDIR)) return 0;
    if (fn->len == 13 && !memcmp(fn->name, "packages.list", 13)) ksu_maybe_track();
    return 0;
}
#else
static int ksu_handle_event_compat(struct fsnotify_group *grp, struct inode *inode, u32 mask, const void *data, int dt, const unsigned char *fn, u32 cookie, struct fsnotify_iter_info *it) {
    (void)grp;(void)inode;(void)data;(void)dt;(void)cookie;(void)it;
    if (!fn || (mask & FS_ISDIR)) return 0;
    if (strlen((const char *)fn) == 13 && !memcmp(fn, "packages.list", 13)) ksu_maybe_track();
    return 0;
}
#endif
static const struct fsnotify_ops ksu_ops = {
#if LINUX_VERSION_CODE >= KERNEL_VERSION(5, 9, 0)
    .handle_inode_event = ksu_handle_inode_event,
#else
    .handle_event = ksu_handle_event_compat,
#endif
};
static int add_mark_on_inode(struct inode *inode, u32 mask, struct fsnotify_mark **out) {
    struct fsnotify_mark *m = kzalloc(sizeof(*m), GFP_KERNEL);
    if (!m) return -ENOMEM;
    fsnotify_init_mark(m, g); m->mask = mask;
    if (fsnotify_add_inode_mark(m, inode, 0)) { fsnotify_put_mark(m); return -EINVAL; }
    *out = m; return 0;
}
static int watch_one_dir(struct watch_dir *wd) {
    int ret = kern_path(wd->path, LOOKUP_FOLLOW, &wd->kpath);
    if (ret) return ret;
    wd->inode = d_inode(wd->kpath.dentry); ihold(wd->inode);
    ret = add_mark_on_inode(wd->inode, wd->mask, &wd->mark);
    if (ret) { path_put(&wd->kpath); iput(wd->inode); wd->inode = NULL; return ret; }
    pr_info("watching %s\n", wd->path); return 0;
}
static void unwatch_one_dir(struct watch_dir *wd) {
    if (wd->mark) { fsnotify_destroy_mark(wd->mark, g); fsnotify_put_mark(wd->mark); wd->mark = NULL; }
    if (wd->inode) { iput(wd->inode); wd->inode = NULL; }
    if (wd->kpath.dentry) { path_put(&wd->kpath); memset(&wd->kpath, 0, sizeof(wd->kpath)); }
}
static struct watch_dir g_watch = { .path = "/data/system", .mask = MASK_SYSTEM };
int ksu_observer_init(void) {
#if LINUX_VERSION_CODE >= KERNEL_VERSION(6, 0, 0)
    g = fsnotify_alloc_group(&ksu_ops, 0);
#else
    g = fsnotify_alloc_group(&ksu_ops);
#endif
    if (IS_ERR(g)) return PTR_ERR(g);
    watch_one_dir(&g_watch); pr_info("observer init done\n"); return 0;
}
void __exit ksu_observer_exit(void) { unwatch_one_dir(&g_watch); fsnotify_put_group(g); }
'''
        write(p,new_c); total+=1; print("  ✅ pkg_observer.c 4.19")

# FIX 7/11 : TWA_RESUME + headers sched
for dp, dn, fn in os.walk(KS):
    for f in fn:
        if not f.endswith(('.c','.h')): continue
        p=os.path.join(dp,f); c=read(p); o=c
        if 'TWA_RESUME' in c and '#ifndef TWA_RESUME' not in c:
            c = inc(c, '<linux/version.h>')
            L=c.split('\n'); last=-1
            for n,l in enumerate(L):
                if l.lstrip().startswith('#include'): last=n
            blk='\n#ifndef TWA_RESUME\n#define TWA_RESUME 0\n#endif\n'
            if last>=0: L.insert(last+1, blk); c='\n'.join(L)
            else: c=blk+c
        if 'put_task_struct' in c:
            c = inc(c,'<linux/sched.h>'); c = inc(c,'<linux/sched/task.h>')
        if any(s in c for s in ('tasklist_lock','init_task','task_pgrp','task_session')) and f.endswith('.c'):
            c = inc(c,'<linux/sched/signal.h>'); c = inc(c,'<linux/sched/task.h>')
        if c!=o: write(p,c); total+=1

# FIX 8 : app_profile.c
p = os.path.join(KS,"policy/app_profile.c")
if os.path.isfile(p):
    c=read(p); o=c
    old='void seccomp_filter_release(struct task_struct *tsk);\n'
    if old in c and '#if LINUX_VERSION_CODE >= KERNEL_VERSION(5, 9, 0)\nvoid seccomp_filter_release' not in c:
        c=c.replace(old,'#if LINUX_VERSION_CODE >= KERNEL_VERSION(5, 9, 0)\n'+old+'#endif\n',1)
    old='    atomic_set(&current->seccomp.filter_count, 0);\n'
    if old in c and '#if LINUX_VERSION_CODE >= KERNEL_VERSION(5, 9, 0)\n    atomic_set' not in c:
        c=c.replace(old,'#if LINUX_VERSION_CODE >= KERNEL_VERSION(5, 9, 0)\n'+old+'#endif\n',1)
    old='    seccomp_filter_release(fake);\n'
    if old in c and '#else\n    put_seccomp_filter(fake);' not in c:
        c=c.replace(old,'#if LINUX_VERSION_CODE >= KERNEL_VERSION(5, 9, 0)\n'+old+'#else\n    put_seccomp_filter(fake);\n#endif\n',1)
    if c!=o: write(p,c); total+=1; print("  ✅ app_profile.c seccomp")

# FIX 9 : sepolicy.c — dual-path COMPLET 4.19
p = os.path.join(KS,"selinux/sepolicy.c")
if os.path.isfile(p):
    c = read(p); o = c
    c = inc(c,'<linux/flex_array.h>')

    # 9a. macros avtab (flex_array en 4.19)
    if 'ksu_avtab_htable_get' not in c and '#define KSU_SUPPORT_ADD_TYPE' in c:
        c = c.replace('#define KSU_SUPPORT_ADD_TYPE\n',
          '#define KSU_SUPPORT_ADD_TYPE\n\n'
          '#if LINUX_VERSION_CODE < KERNEL_VERSION(5, 10, 0)\n'
          '#define ksu_avtab_htable_get(h,i) ((struct avtab_node *)flex_array_get_ptr((h).htable,(i)))\n'
          '#define ksu_avtab_htable_set(h,i,v) flex_array_put_ptr((h).htable,(i),(v),GFP_ATOMIC)\n'
          '#else\n'
          '#define ksu_avtab_htable_get(h,i) ((h).htable[(i)])\n'
          '#define ksu_avtab_htable_set(h,i,v) ((h).htable[(i)] = (v))\n'
          '#endif\n', 1)
    c = c.replace('for (n = db->te_avtab.htable[i]; n; prev = n, n = n->next) {',
                  'for (n = ksu_avtab_htable_get(db->te_avtab, i); n; prev = n, n = n->next) {', 1)
    c = c.replace('db->te_avtab.htable[i] = n->next;',
                  'ksu_avtab_htable_set(db->te_avtab, i, n->next);', 1)
    c = c.replace('removed.htable[0] = n;',
                  'ksu_avtab_htable_set(removed, 0, n);', 1)

    # 9b. add_filename_trans : API 5.9+ vs hashtab 4.19
    old_open = ('static bool add_filename_trans(struct policydb *db, const char *s, const char *t, const char *c, const char *d,\n'
                '                               const char *o)\n{\n    struct type_datum *src, *tgt, *def;')
    new_open = '#if LINUX_VERSION_CODE >= KERNEL_VERSION(5, 9, 0)\n' + old_open
    if old_open in c and '#if LINUX_VERSION_CODE >= KERNEL_VERSION(5, 9, 0)\nstatic bool add_filename_trans' not in c:
        c = c.replace(old_open, new_open, 1)

    old_close = 'free_trans:\n    kfree(trans);\nout:\n    return false;\n}'
    new_close = r'''free_trans:
    kfree(trans);
out:
    return false;
}
#else
/* 4.19 : filename_trans = {stype,ttype,tclass,name}, datum = {otype},
 *        db->filename_trans est un hashtab, ttypes est un ebitmap */
static bool add_filename_trans(struct policydb *db, const char *s, const char *t, const char *c, const char *d,
                               const char *o)
{
    struct type_datum *src, *tgt, *def;
    struct class_datum *cls;
    struct filename_trans key;
    struct filename_trans_datum *datum;
    struct filename_trans *new_key;
    struct filename_trans_datum *new_datum;
    int rc;

    src = symtab_search(&db->p_types, s);
    if (!src) { pr_warn("source type %s does not exist\n", s); return false; }
    tgt = symtab_search(&db->p_types, t);
    if (!tgt) { pr_warn("target type %s does not exist\n", t); return false; }
    cls = symtab_search(&db->p_classes, c);
    if (!cls) { pr_warn("class %s does not exist\n", c); return false; }
    def = symtab_search(&db->p_types, d);
    if (!def) { pr_warn("default type %s does not exist\n", d); return false; }

    key.stype = src->value;
    key.ttype = tgt->value;
    key.tclass = cls->value;
    key.name = o;

    datum = hashtab_search(db->filename_trans, &key);
    if (datum) { datum->otype = def->value; return true; }

    new_key = kzalloc(sizeof(*new_key), GFP_KERNEL);
    if (!new_key) return false;
    new_key->stype = src->value;
    new_key->ttype = tgt->value;
    new_key->tclass = cls->value;
    new_key->name = kstrdup(o, GFP_KERNEL);
    if (!new_key->name) { kfree(new_key); return false; }

    new_datum = kzalloc(sizeof(*new_datum), GFP_KERNEL);
    if (!new_datum) { kfree(new_key->name); kfree(new_key); return false; }
    new_datum->otype = def->value;

    rc = hashtab_insert(db->filename_trans, new_key, new_datum);
    if (rc) { kfree(new_datum); kfree(new_key->name); kfree(new_key); return false; }

    ebitmap_set_bit(&db->filename_trans_ttypes, tgt->value, 1);
    return true;
}
#endif'''
    if old_close in c and '#else\n/* 4.19 : filename_trans' not in c:
        c = c.replace(old_close, new_close, 1)

    # 9c. add_type : tableaux 5.10+ vs flex_array 4.19
    m = re.search(r'^static bool add_type\(struct policydb \*db, const char \*type_name, bool attr\)\n\{', c, re.MULTILINE)
    if m and 'KSU_ADD_TYPE_FLEX_ARRAY' not in c:
        start = m.start(); depth = 0; end = -1; i = m.end() - 1
        while i < len(c):
            if c[i] == '{':
                depth += 1
            elif c[i] == '}':
                depth -= 1
                if depth == 0:
                    end = i; break
            i += 1
        if end > 0:
            orig_func = c[start:end+1]
            flex_version = r'''static bool add_type_flex_419(struct policydb *db, const char *type_name, bool attr) {
    /* KSU_ADD_TYPE_FLEX_ARRAY */
    struct type_datum *type = symtab_search(&db->p_types, type_name);
    if (type) { pr_warn("Type %s already exists\n", type_name); return true; }

    u32 value = ++db->p_types.nprim;
    int k;
    void *zero = NULL;
    struct ebitmap empty_bm;

    type = (struct type_datum *)kzalloc(sizeof(struct type_datum), GFP_KERNEL);
    if (!type) { pr_err("add_type: alloc type_datum failed.\n"); return false; }
    type->primary = 1;
    type->value = value;
    type->attribute = attr;
    char *key = kstrdup(type_name, GFP_KERNEL);
    if (!key) { pr_err("add_type: alloc key failed.\n"); return false; }
    if (symtab_insert(&db->p_types, key, type)) { pr_err("add_type: insert symtab failed.\n"); return false; }

    struct flex_array *new_tama = flex_array_alloc(sizeof(struct ebitmap), value, GFP_KERNEL);
    if (!new_tama) { pr_err("add_type: flex_array_alloc type_attr_map_array failed\n"); return false; }
    memset(&empty_bm, 0, sizeof(empty_bm));
    for (k = 0; k < value; k++)
        flex_array_put(new_tama, k, &empty_bm, GFP_KERNEL);
    for (k = 0; k < value - 1; k++) {
        struct ebitmap *old_bm = (struct ebitmap *)flex_array_get(db->type_attr_map_array, k);
        struct ebitmap *new_bm = (struct ebitmap *)flex_array_get(new_tama, k);
        if (old_bm && new_bm)
            ebitmap_cpy(new_bm, old_bm);
    }
    flex_array_free(db->type_attr_map_array);
    db->type_attr_map_array = new_tama;
    {
        struct ebitmap *new_slot = (struct ebitmap *)flex_array_get(new_tama, value - 1);
        if (new_slot) {
            ebitmap_init(new_slot);
            ebitmap_set_bit(new_slot, value - 1, 1);
        }
    }

    struct flex_array *new_tvts = flex_array_alloc(sizeof(void *), value, GFP_KERNEL);
    if (!new_tvts) { pr_err("add_type: flex_array_alloc type_val_to_struct_array failed\n"); return false; }
    for (k = 0; k < value; k++)
        flex_array_put_ptr(new_tvts, k, zero, GFP_KERNEL);
    for (k = 0; k < value - 1; k++) {
        void *pv = flex_array_get_ptr(db->type_val_to_struct_array, k);
        if (pv) flex_array_put_ptr(new_tvts, k, pv, GFP_KERNEL);
    }
    flex_array_free(db->type_val_to_struct_array);
    db->type_val_to_struct_array = new_tvts;
    flex_array_put_ptr(new_tvts, value - 1, type, GFP_KERNEL);

    struct flex_array *new_names = flex_array_alloc(sizeof(char *), value, GFP_KERNEL);
    if (!new_names) { pr_err("add_type: flex_array_alloc sym_val_to_name failed\n"); return false; }
    for (k = 0; k < value; k++)
        flex_array_put_ptr(new_names, k, zero, GFP_KERNEL);
    for (k = 0; k < value - 1; k++) {
        void *pv = flex_array_get_ptr(db->sym_val_to_name[SYM_TYPES], k);
        if (pv) flex_array_put_ptr(new_names, k, pv, GFP_KERNEL);
    }
    flex_array_free(db->sym_val_to_name[SYM_TYPES]);
    db->sym_val_to_name[SYM_TYPES] = new_names;
    flex_array_put_ptr(new_names, value - 1, key, GFP_KERNEL);

    int i;
    for (i = 0; i < db->p_roles.nprim; ++i) {
        ebitmap_set_bit(&db->role_val_to_struct[i]->types, value - 1, 1);
    }
    return true;
}
'''
            wrapped = orig_func.replace(
                'static bool add_type(struct policydb *db, const char *type_name, bool attr)\n{',
                'static bool add_type_5_10(struct policydb *db, const char *type_name, bool attr)\n{', 1)
            new_func = ('#if LINUX_VERSION_CODE >= KERNEL_VERSION(5, 10, 0)\n' + wrapped + '\n#else\n'
                        + flex_version + '\n#endif\n\n'
                        'static bool add_type(struct policydb *db, const char *type_name, bool attr) {\n'
                        '#if LINUX_VERSION_CODE >= KERNEL_VERSION(5, 10, 0)\n'
                        '    return add_type_5_10(db, type_name, attr);\n'
                        '#else\n'
                        '    return add_type_flex_419(db, type_name, attr);\n'
                        '#endif\n'
                        '}')
            c = c[:start] + new_func + c[end+1:]

    # 9d. sattr
    old = '    struct ebitmap *sattr = &db->type_attr_map_array[type->value - 1];'
    new = ('#if LINUX_VERSION_CODE >= KERNEL_VERSION(5, 10, 0)\n' + old +
           '\n#else\n    struct ebitmap *sattr = (struct ebitmap *)flex_array_get(db->type_attr_map_array, type->value - 1);\n#endif')
    if old in c and new not in c:
        c = c.replace(old, new, 1)

    # 9e. ksu_destroy_sepolicy / ksu_dup_sepolicy
    old = ('void ksu_destroy_sepolicy(struct selinux_policy *pol)\n{\n    policydb_destroy(&pol->policydb);\n'
           '    kfree(pol);\n}\n\nstruct selinux_policy *ksu_dup_sepolicy(struct selinux_policy *old_pol)\n{')
    if old in c and '#if LINUX_VERSION_CODE >= KERNEL_VERSION(5, 10, 0)\nvoid ksu_destroy_sepolicy' not in c:
        c = c.replace(old, '#if LINUX_VERSION_CODE >= KERNEL_VERSION(5, 10, 0)\n' + old, 1)
    oc = 'out_free_data:\n    kvfree(data);\n\n    return ERR_PTR(ret);\n}\n'
    nc = (oc + '#else\n'
          '/* 4.19 : pas de struct selinux_policy ; policydb modifié en place dans rules.c */\n'
          'void ksu_destroy_sepolicy(struct selinux_policy *pol) { (void)pol; }\n'
          'struct selinux_policy *ksu_dup_sepolicy(struct selinux_policy *old_pol)\n'
          '{\n    (void)old_pol;\n    return ERR_PTR(-EOPNOTSUPP);\n}\n#endif\n')
    if oc in c and '#else\n/* 4.19 : pas de struct selinux_policy' not in c:
        c = c.replace(oc, nc, 1)

    if c != o:
        write(p,c); total+=1; print("  ✅ sepolicy.c : dual-path COMPLET (avtab + filename_trans + add_type)")

# FIX 10 : minmax.h
for dp,dn,fn in os.walk(KS):
    for f in fn:
        if not f.endswith(('.c','.h')): continue
        p=os.path.join(dp,f); c=read(p)
        if '#include <linux/minmax.h>' in c and 'KSU_MINMAX_COMPAT' not in c:
            c=c.replace('#include <linux/minmax.h>','/* KSU_MINMAX_COMPAT */\n#include <linux/kernel.h>',1)
            write(p,c); total+=1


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
            # délimiter le corps de la fonction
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
                # 1. variable preinit_fd
                if 'bool is_su_session = false;' in body:
                    body = body.replace('bool is_su_session = false;',
                                        'bool is_su_session = false;\n\tint preinit_fd = 0;',1)
                else:
                    body = body.replace('\tint retval;', '\tint retval;\n#ifdef CONFIG_KSU_SUSFS\n\tint preinit_fd = 0;\n#endif',1)
                # 2. setup : après le bloc sucompat (label orig_flow)
                if 'orig_flow:\n#endif' in body:
                    body = body.replace('orig_flow:\n#endif',
                        'orig_flow:\n#endif\n#ifdef CONFIG_KSU_SUSFS\n'
                        '\tpreinit_fd = ksu_setup_preinit_file(&filename, &argv);\n#endif',1)
                # 3. post : AVANT chaque putname(filename) (succès ET erreur)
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

# ===== FIX 14 : path_hide.c — open_how / RESOLVE_* / __NR_openat2 absents avant 5.6 =====
p = os.path.join(KS, "feature/path_hide.c")
if os.path.isfile(p):
    c = read(p)
    if "KSU_PATH_HIDE_OPENAT2_419" not in c:
        stub = r'''
/* KSU_PATH_HIDE_OPENAT2_419 — compat 4.19 (openat2 n'existe pas avant 5.6) */
#if LINUX_VERSION_CODE < KERNEL_VERSION(5, 6, 0)
#ifndef _KSU_OPEN_HOW_STUB
#define _KSU_OPEN_HOW_STUB
struct open_how {
	__u64 flags;
	__u64 mode;
	__u64 resolve;
};
#ifndef OPEN_HOW_SIZE_VER0
#define OPEN_HOW_SIZE_VER0 sizeof(struct open_how)
#endif
/* Flags RESOLVE_* / LOOKUP_* absents → no-op */
#ifndef RESOLVE_NO_XDEV
#define RESOLVE_NO_XDEV         0x01
#endif
#ifndef RESOLVE_NO_MAGICLINKS
#define RESOLVE_NO_MAGICLINKS   0x02
#endif
#ifndef RESOLVE_NO_SYMLINKS
#define RESOLVE_NO_SYMLINKS     0x04
#endif
#ifndef RESOLVE_BENEATH
#define RESOLVE_BENEATH         0x08
#endif
#ifndef RESOLVE_IN_ROOT
#define RESOLVE_IN_ROOT         0x10
#endif
#ifndef RESOLVE_CACHED
#define RESOLVE_CACHED          0x20
#endif
#ifndef LOOKUP_NO_XDEV
#define LOOKUP_NO_XDEV          0
#endif
#ifndef LOOKUP_NO_MAGICLINKS
#define LOOKUP_NO_MAGICLINKS    0
#endif
#ifndef LOOKUP_NO_SYMLINKS
#define LOOKUP_NO_SYMLINKS      0
#endif
#ifndef LOOKUP_BENEATH
#define LOOKUP_BENEATH          0
#endif
#ifndef LOOKUP_IN_ROOT
#define LOOKUP_IN_ROOT          0
#endif
#ifndef LOOKUP_CACHED
#define LOOKUP_CACHED           0
#endif
/* Numéros de syscall absents sur 4.19 */
#ifndef __NR_openat2
#define __NR_openat2            437   /* valeur arm64 moderne, juste pour compiler */
#endif
#ifndef __NR_openat2_time32
#define __NR_openat2_time32     437
#endif
#endif /* _KSU_OPEN_HOW_STUB */
#endif /* < 5.6 */
'''
        if '#include <linux/version.h>' in c:
            c = c.replace(
                '#include <linux/version.h>',
                '#include <linux/version.h>\n' + stub,
                1
            )
        else:
            idx = c.find('#include "util.h"')
            if idx >= 0:
                end = c.find('\n', idx) + 1
                c = c[:end] + stub + c[end:]
            else:
                c = stub + c

        write(p, c)
        total += 1
        print("  ✅ path_hide.c : stub open_how + RESOLVE_* + __NR_openat2 pour 4.19")
		
# ===== FIX 15 : stub susfs_is_fuse_dirent_sus_path (absent du port SUSFS 4.19) =====
# path_hide.c le référence sous CONFIG_KSU_SUSFS_SUS_PATH.
# On fournit un weak stub qui retourne toujours false (= "pas sus").
p = os.path.join(KS, "feature/path_hide.c")
if os.path.isfile(p):
    c = read(p)
    if "KSU_SUSFS_FUSE_DIRENT_STUB_419" not in c:
        stub = r'''
/* KSU_SUSFS_FUSE_DIRENT_STUB_419 */
#if defined(CONFIG_KSU_SUSFS_SUS_PATH)
#include <linux/fs.h>
__attribute__((weak)) bool susfs_is_fuse_dirent_sus_path(struct super_block *sb, u64 ino)
{
	(void)sb;
	(void)ino;
	return false;
}
#endif
'''
        # Insérer juste après le marqueur openat2 (ou après version.h)
        if "KSU_PATH_HIDE_OPENAT2_419" in c:
            # après le bloc openat2
            marker = "KSU_PATH_HIDE_OPENAT2_419"
            idx = c.find(marker)
            # trouver la fin du #endif correspondant au bloc
            end_if = c.find("#endif /* < 5.6 */", idx)
            if end_if < 0:
                end_if = c.find("#endif", idx)
            if end_if >= 0:
                end_line = c.find("\n", end_if) + 1
                c = c[:end_line] + stub + c[end_line:]
            else:
                c = stub + c
        elif '#include <linux/version.h>' in c:
            c = c.replace(
                '#include <linux/version.h>',
                '#include <linux/version.h>\n' + stub,
                1
            )
        else:
            c = stub + c

        write(p, c)
        total += 1
        print("  ✅ path_hide.c : weak stub susfs_is_fuse_dirent_sus_path pour 4.19")

# ===== FIX 16 : sepolicy.c — selinux_policy + nettoyage guards 4.19 =====
p = os.path.join(KS, "selinux/sepolicy.c")
if os.path.isfile(p):
    c = read(p)

    # Nettoyer d'éventuels restes cassés des patches précédents
    for marker in (
        "KSU_SEPOLICY_419_COMPAT",
        "KSU_TYPE_VAL_GUARD",
        "KSU_TYPE_VAL_TO_STRUCT",
        "KSU_HAS_TYPE_VAL_TO_STRUCT",
    ):
        if marker in c:
            # On ne tente pas de parser tout : on signale ; le rebuild propre repart de sources fraîches
            pass

    if "KSU_SEPOLICY_MINIMAL_419" not in c:
        # Définition minimale de struct selinux_policy si le kernel ne l'expose pas
        minimal = r'''
/* KSU_SEPOLICY_MINIMAL_419 */
#include <linux/version.h>
#if LINUX_VERSION_CODE < KERNEL_VERSION(5, 10, 0)
#ifndef KSU_SEPOLICY_STRUCT_DEFINED_419
#define KSU_SEPOLICY_STRUCT_DEFINED_419
/* Minimal mirror of modern selinux_policy for 4.19 builds */
struct selinux_policy {
	struct sidtab *sidtab;
	struct policydb policydb;
	u32 latest_granting;
};
#endif
#endif /* < 5.10 */
'''
        if '#include <linux/version.h>' in c:
            c = c.replace(
                '#include <linux/version.h>',
                '#include <linux/version.h>\n' + minimal,
                1
            )
        else:
            c = minimal + c

        # Accès type_val_to_struct : macros safe
        if "KSU_TYPE_VAL_ACCESS_419" not in c:
            access = r'''
/* KSU_TYPE_VAL_ACCESS_419 */
#if LINUX_VERSION_CODE < KERNEL_VERSION(5, 10, 0)
#define KSU_TYPE_VAL_TO_STRUCT(db, i) ((struct type_datum *)NULL)
#define KSU_HAS_TYPE_VAL_TO_STRUCT(db) (0)
#else
#define KSU_TYPE_VAL_TO_STRUCT(db, i) ((db)->type_val_to_struct[(i)])
#define KSU_HAS_TYPE_VAL_TO_STRUCT(db) (!!(db)->type_val_to_struct)
#endif
'''
            if '#include <linux/version.h>' in c:
                c = c.replace(
                    '#include <linux/version.h>',
                    '#include <linux/version.h>\n' + access,
                    1
                )
            else:
                c = access + c

            c = c.replace(
                'if (!db->type_val_to_struct || !orig_db->type_val_to_struct)',
                'if (!KSU_HAS_TYPE_VAL_TO_STRUCT(db) || !KSU_HAS_TYPE_VAL_TO_STRUCT(orig_db))'
            )
            c = c.replace(
                'const struct type_datum *lt = db->type_val_to_struct[i];',
                'const struct type_datum *lt = KSU_TYPE_VAL_TO_STRUCT(db, i);'
            )
            c = c.replace(
                'const struct type_datum *ot = orig_db->type_val_to_struct[i];',
                'const struct type_datum *ot = KSU_TYPE_VAL_TO_STRUCT(orig_db, i);'
            )
            c = c.replace(
                'source = policydb->type_val_to_struct[scontext->type - 1];',
                'source = KSU_TYPE_VAL_TO_STRUCT(policydb, scontext->type - 1);'
            )
            c = c.replace(
                'target = policydb->type_val_to_struct[tcontext->type - 1];',
                'target = KSU_TYPE_VAL_TO_STRUCT(policydb, tcontext->type - 1);'
            )

        # sym_val_to_name : cast défensif flex_array / char**
        c = c.replace(
            'char *const *live_names = db->sym_val_to_name[sym_num];',
            'char *const *live_names = (char *const *)(void *)db->sym_val_to_name[sym_num];'
        )
        c = c.replace(
            'char *const *orig_names = orig_db->sym_val_to_name[sym_num];',
            'char *const *orig_names = (char *const *)(void *)orig_db->sym_val_to_name[sym_num];'
        )

        write(p, c)
        total += 1
        print("  ✅ sepolicy.c : struct selinux_policy minimale + type_val guards (4.19)")

print(f"  ✅ portage 4.19 : {total} fichier(s)")
FIXEOF

# ==================== 4c. FIX 18 : sepolicy.c (orphelin 9e) ====================
python3 - "$KSU_DIR" <<'FIX18' 2>&1 | tee -a "$AUDIT"
import os, re, sys
ksu = sys.argv[1]
p = os.path.join(ksu, "selinux/sepolicy.c")
c = open(p).read()
IF = "#if LINUX_VERSION_CODE >= KERNEL_VERSION(5, 10, 0)\n"
if IF + "void ksu_destroy_sepolicy" not in c:
    c, n = re.subn(r"#else\n/\* 4\.19 : pas de struct selinux_policy.*?\n#endif\n", "", c, flags=re.S)
    stubs = {
        "ksu_destroy_sepolicy": "void ksu_destroy_sepolicy(struct selinux_policy *pol) { (void)pol; }",
        "ksu_dup_sepolicy": "struct selinux_policy *ksu_dup_sepolicy(struct selinux_policy *old_pol)\n"
                            "{ (void)old_pol; return ERR_PTR(-EOPNOTSUPP); }",
    }
    for name, stub in stubs.items():
        m = re.search(r"^[A-Za-z_][\w \t\*]*\b%s\s*\([^)]*\)\s*\{" % name, c, re.M)
        if not m:
            sys.exit("❌ %s introuvable" % name)
        i, depth = m.end(), 1
        while depth:
            depth += {"{": 1, "}": -1}.get(c[i], 0)
            i += 1
        c = c[:m.start()] + IF + c[m.start():i] + "\n#else\n" + stub + "\n#endif\n" + c[i:]
    open(p, "w").write(c)
    print("✅ sepolicy.c : gardes corrigées (%d bloc orphelin retiré)" % n)

FIX18
[ "${PIPESTATUS[0]}" -eq 0 ] || exit 1

# ==================== 4d. FIX 19 : selinux_hide.c stage 1+2a (4.19) ====================
cat > /tmp/ksu419_stub.c <<'STUBEOF'
/* KSU_SELINUX_HIDE_419_GATE
 * Stage 1 : identique a la version stable (kprobe security_load_policy,
 * mutex+vmalloc dans le pre_handler -> prouve sans danger sur ce device).
 * Stage 2a : kretprobe sur sel_write_context, masquage reel. On n'appelle
 * plus string_to_context_struct / context_struct_to_string via un pointeur
 * resolu par kallsyms (suspect numero 1 du bootloop precedent : violation
 * CFI probable sur un appel indirect vers une fonction static). On recopie
 * leur logique comme nos PROPRES fonctions, appelees normalement -- memes
 * briques (hashtab_search, mls_context_to_sid, policydb_context_isvalid)
 * que rules.c utilise deja avec succes ailleurs dans ce driver.
 *
 * Correctif du filtre (2026-12-31) : un outil de detection de root demande
 * le root via su AVANT d'interroger /sys/fs/selinux/context, donc le shell
 * qui pose la question tourne en UID 0 (pas >= 10000) mais dans le domaine
 * SELinux "ksu" injecte par KernelSU. Le filtre par UID seul exemptait donc
 * a tort ce cas precis, qui est le seul a pouvoir reellement ouvrir ce
 * fichier. On masque desormais pour : UID applicatif (>= 10000) OU domaine
 * SELinux courant == "ksu" (resolu dans la politique VIVANTE, pas le backup,
 * via les memes briques hashtab_search/sidtab_search que le reste de ce
 * fichier et que rules.c). */
#include <linux/workqueue.h>
#include <linux/mutex.h>
#include <linux/kprobes.h>
#include <linux/vmalloc.h>
#include <linux/cred.h>
#include "ss/policydb.h"
#include "ss/mls.h"

bool ksu_selinux_hide_enabled __read_mostly = false;
bool ksu_selinux_hide_running __read_mostly = false;

/* ===================== Stage 1 : identique a la version stable ===================== */

static void *ksu419_orig_data;
static size_t ksu419_orig_len;
static bool ksu419_orig_captured;
static DEFINE_MUTEX(ksu419_capture_mutex);

static struct policydb ksu419_backup_db;
static struct sidtab ksu419_backup_sidtab;
static bool ksu419_backup_ready;
static DEFINE_MUTEX(ksu419_backup_mutex);

static int ksu419_load_pre(struct kprobe *p, struct pt_regs *regs)
{
	void *data = (void *)regs->regs[1];
	size_t len = (size_t)regs->regs[2];

	if (!data || !len)
		return 0;

	mutex_lock(&ksu419_capture_mutex);
	if (!ksu419_orig_captured) {
		void *copy = vmalloc(len);

		if (copy) {
			memcpy(copy, data, len);
			if (ksu419_orig_data)
				vfree(ksu419_orig_data);
			ksu419_orig_data = copy;
			ksu419_orig_len = len;
			ksu419_orig_captured = true;
			pr_info("selinux_hide: captured original policy load (%zu bytes)\n",
				len);
		} else {
			pr_err("selinux_hide: vmalloc capture failed\n");
		}
	}
	mutex_unlock(&ksu419_capture_mutex);
	return 0;
}

static struct kprobe ksu419_load_kp = {
	.symbol_name = "security_load_policy",
	.pre_handler = ksu419_load_pre,
};

static int ksu419_hook_load(void)
{
	int ret = register_kprobe(&ksu419_load_kp);

	if (ret) {
		pr_err("selinux_hide: register_kprobe(security_load_policy) err: %d\n", ret);
		return ret;
	}
	pr_info("selinux_hide: kprobe on security_load_policy installed\n");
	return 0;
}

static int ksu419_build_backup(void)
{
	struct policy_file pf;
	int rc;

	mutex_lock(&ksu419_backup_mutex);
	if (ksu419_backup_ready) {
		rc = 0;
		goto out;
	}
	if (!ksu419_orig_captured) {
		rc = -EAGAIN;
		goto out;
	}

	memset(&pf, 0, sizeof(pf));
	pf.data = ksu419_orig_data;
	pf.len = ksu419_orig_len;

	memset(&ksu419_backup_db, 0, sizeof(ksu419_backup_db));
	memset(&ksu419_backup_sidtab, 0, sizeof(ksu419_backup_sidtab));

	rc = policydb_read(&ksu419_backup_db, &pf);
	if (rc) {
		pr_err("selinux_hide: backup policydb_read failed: %d\n", rc);
		goto out;
	}

	rc = policydb_load_isids(&ksu419_backup_db, &ksu419_backup_sidtab);
	if (rc) {
		pr_err("selinux_hide: backup policydb_load_isids failed: %d\n", rc);
		policydb_destroy(&ksu419_backup_db);
		goto out;
	}

	ksu419_backup_ready = true;
	pr_info("selinux_hide: backup policy built (policyvers=%u)\n",
		ksu419_backup_db.policyvers);
	rc = 0;
out:
	mutex_unlock(&ksu419_backup_mutex);
	return rc;
}

/* ===================== Resolution du domaine "ksu" (politique vivante) ===================== */

static u32 ksu419_ksu_type_value;
static bool ksu419_ksu_type_ready __read_mostly;

static int ksu419_resolve_live_ksu_type(void)
{
	struct policydb *live_db;
	struct type_datum *t;
	int rc = -EAGAIN;

	read_lock(&selinux_state.ss->policy_rwlock);
	live_db = &selinux_state.ss->policydb;
	t = hashtab_search(live_db->p_types.table, "ksu");
	if (t) {
		ksu419_ksu_type_value = t->value;
		rc = 0;
	}
	read_unlock(&selinux_state.ss->policy_rwlock);
	return rc;
}

/* true si le process appelant doit voir la politique d'origine :
 * soit une appli classique (UID >= 10000), soit un shell deja eleve
 * par KernelSU (domaine "ksu" dans la politique vivante). */
static bool ksu419_current_is_masked_target(void)
{
	struct sidtab *live_sidtab;
	struct context *ctx;
	bool match = false;

	if (current_uid().val >= 10000)
		return true;

	if (!READ_ONCE(ksu419_ksu_type_ready))
		return false;

	read_lock(&selinux_state.ss->policy_rwlock);
	live_sidtab = selinux_state.ss->sidtab;
	ctx = sidtab_search(live_sidtab, current_sid());
	if (ctx && ctx->type == ksu419_ksu_type_value)
		match = true;
	read_unlock(&selinux_state.ss->policy_rwlock);
	return match;
}

/* ===================== Stage 2a : masquage reel, sans appel indirect ===================== */

/* Copie adaptee de string_to_context_struct() (security/selinux/ss/services.c).
 * Memes briques (hashtab_search, mls_context_to_sid, policydb_context_isvalid)
 * que celles deja utilisees avec succes par rules.c dans ce driver. */
static int ksu419_string_to_context_struct(struct policydb *pol, struct sidtab *sidtabp,
					   char *scontext, struct context *ctx, u32 def_sid)
{
	struct role_datum *role;
	struct type_datum *typdatum;
	struct user_datum *usrdatum;
	char *scontextp, *p, oldc;
	int rc = -EINVAL;

	context_init(ctx);

	scontextp = scontext;

	p = scontextp;
	while (*p && *p != ':')
		p++;
	if (*p == 0)
		goto out;
	*p++ = 0;

	usrdatum = hashtab_search(pol->p_users.table, scontextp);
	if (!usrdatum)
		goto out;
	ctx->user = usrdatum->value;

	scontextp = p;
	while (*p && *p != ':')
		p++;
	if (*p == 0)
		goto out;
	*p++ = 0;

	role = hashtab_search(pol->p_roles.table, scontextp);
	if (!role)
		goto out;
	ctx->role = role->value;

	scontextp = p;
	while (*p && *p != ':')
		p++;
	oldc = *p;
	*p++ = 0;

	typdatum = hashtab_search(pol->p_types.table, scontextp);
	if (!typdatum || typdatum->attribute)
		goto out;
	ctx->type = typdatum->value;

	rc = mls_context_to_sid(pol, oldc, p, ctx, sidtabp, def_sid);
	if (rc)
		goto out;

	rc = -EINVAL;
	if (!policydb_context_isvalid(pol, ctx))
		goto out;
	rc = 0;
out:
	if (rc)
		context_destroy(ctx);
	return rc;
}

/* Copie adaptee de context_struct_to_string() (meme fichier). */
static int ksu419_context_struct_to_string(struct policydb *p, struct context *context,
					   char **scontext, u32 *scontext_len)
{
	char *scontextp;

	if (scontext)
		*scontext = NULL;
	*scontext_len = 0;

	if (context->len) {
		*scontext_len = context->len;
		if (scontext) {
			*scontext = kstrdup(context->str, GFP_ATOMIC);
			if (!(*scontext))
				return -ENOMEM;
		}
		return 0;
	}

	*scontext_len += strlen(sym_name(p, SYM_USERS, context->user - 1)) + 1;
	*scontext_len += strlen(sym_name(p, SYM_ROLES, context->role - 1)) + 1;
	*scontext_len += strlen(sym_name(p, SYM_TYPES, context->type - 1)) + 1;
	*scontext_len += mls_compute_context_len(p, context);

	if (!scontext)
		return 0;

	scontextp = kmalloc(*scontext_len, GFP_ATOMIC);
	if (!scontextp)
		return -ENOMEM;
	*scontext = scontextp;

	scontextp += sprintf(scontextp, "%s:%s:%s",
			     sym_name(p, SYM_USERS, context->user - 1),
			     sym_name(p, SYM_ROLES, context->role - 1),
			     sym_name(p, SYM_TYPES, context->type - 1));

	mls_sid_to_context(p, context, &scontextp);
	*scontextp = 0;
	return 0;
}

struct ksu419_ctx_entry_data {
	char *saved_input;
	char *buf;
	size_t size;
};

/* sel_write_context(struct file *file, char *buf, size_t size)
 * aarch64 ABI : x0=file, x1=buf, x2=size
 * Logs systématiques pour prouver les hits kretprobe. */
static int ksu419_ctx_entry(struct kretprobe_instance *ri, struct pt_regs *regs)
{
	struct ksu419_ctx_entry_data *data = (void *)ri->data;
	char *buf = (char *)regs->regs[1];
	size_t size = (size_t)regs->regs[2];
	uid_t uid = current_uid().val;
	bool target;

	data->buf = NULL;
	data->saved_input = NULL;
	data->size = 0;

	target = READ_ONCE(ksu419_backup_ready) &&
		 ksu419_current_is_masked_target() &&
		 buf && size;

	/* Log TOUJOURS le hit (même si target=0) */
	pr_info("selinux_hide: CONTEXT entry uid=%u size=%zu target=%d\n",
		uid, size, target ? 1 : 0);

	if (!target)
		return 0;

	data->saved_input = kmemdup_nul(buf, size, GFP_ATOMIC);
	if (!data->saved_input) {
		pr_warn("selinux_hide: CONTEXT entry uid=%u kmemdup failed\n", uid);
		return 0;
	}
	data->buf = buf;
	data->size = size;
	return 0;
}

static int ksu419_ctx_ret(struct kretprobe_instance *ri, struct pt_regs *regs)
{
	struct ksu419_ctx_entry_data *data = (void *)ri->data;
	struct context ctx;
	char *canon = NULL;
	u32 len = 0;
	int rc;
	uid_t uid = current_uid().val;
	long orig_ret = (long)regs->regs[0];

	if (!data->saved_input)
		return 0;

	if (!READ_ONCE(ksu419_backup_ready)) {
		pr_info("selinux_hide: CONTEXT ret uid=%u skip (no backup) orig_ret=%ld\n",
			uid, orig_ret);
		kfree(data->saved_input);
		return 0;
	}

	rc = ksu419_string_to_context_struct(&ksu419_backup_db, &ksu419_backup_sidtab,
					     data->saved_input, &ctx, SECSID_NULL);
	if (rc) {
		pr_info("selinux_hide: CONTEXT ret uid=%u string_to_ctx rc=%d -> -EINVAL\n",
			uid, rc);
		regs->regs[0] = (unsigned long)-EINVAL;
		goto out_free;
	}

	rc = ksu419_context_struct_to_string(&ksu419_backup_db, &ctx, &canon, &len);
	context_destroy(&ctx);
	if (rc || !canon) {
		pr_info("selinux_hide: CONTEXT ret uid=%u ctx_to_string rc=%d -> -EINVAL\n",
			uid, rc);
		regs->regs[0] = (unsigned long)-EINVAL;
		goto out_free;
	}

	if (len > data->size) {
		pr_info("selinux_hide: CONTEXT ret uid=%u ERANGE need=%u have=%zu\n",
			uid, len, data->size);
		kfree(canon);
		regs->regs[0] = (unsigned long)-ERANGE;
		goto out_free;
	}

	memcpy(data->buf, canon, len);
	kfree(canon);
	regs->regs[0] = len;
	pr_info("selinux_hide: CONTEXT masked uid=%u len=%u (was orig_ret=%ld)\n",
		uid, len, orig_ret);

out_free:
	kfree(data->saved_input);
	return 0;
}

static struct kretprobe ksu419_ctx_krp = {
	.kp.symbol_name = "sel_write_context",
	.entry_handler = ksu419_ctx_entry,
	.handler = ksu419_ctx_ret,
	.data_size = sizeof(struct ksu419_ctx_entry_data),
	.maxactive = 20,
};
static bool ksu419_ctx_kp_reg;


/* ===================== ACCESS (même niveau que CONTEXT) ===================== */
struct ksu419_acc_entry_data {
	bool target;
	char *buf;
	size_t size;
};

static int ksu419_acc_entry(struct kretprobe_instance *ri, struct pt_regs *regs)
{
	struct ksu419_acc_entry_data *data = (void *)ri->data;
	char *buf = (char *)regs->regs[1];
	size_t size = (size_t)regs->regs[2];
	uid_t uid = current_uid().val;
	bool target;

	data->target = false;
	data->buf = NULL;
	data->size = 0;

	target = READ_ONCE(ksu419_backup_ready) &&
		 ksu419_current_is_masked_target() &&
		 buf && size;

	pr_info("selinux_hide: ACCESS entry uid=%u size=%zu target=%d\n",
		uid, size, target ? 1 : 0);

	if (!target)
		return 0;

	data->target = true;
	data->buf = buf;
	data->size = size;
	return 0;
}

/*
 * Après le calcul stock (policy live), réécriture de la réponse AV pour les
 * cibles masquées : allowed/auditallow = 0. L'appelant ne voit plus les
 * décisions injectées KernelSU.
 * Format 4.19/AOSP : "%x %x %x %x %u %x"
 * (allowed auditallow auditdeny decided seqno flags — ordre selon noyau ;
 *  on préserve seqno si présent dans la réponse d'origine).
 */
static int ksu419_acc_ret(struct kretprobe_instance *ri, struct pt_regs *regs)
{
	struct ksu419_acc_entry_data *data = (void *)ri->data;
	uid_t uid = current_uid().val;
	long orig_ret = (long)regs->regs[0];
	unsigned int seqno = 0;
	int n;

	if (!data->target)
		return 0;

	if (!READ_ONCE(ksu419_backup_ready) || !data->buf || data->size < 16) {
		pr_info("selinux_hide: ACCESS ret uid=%u skip (ready/buf) orig_ret=%ld\n",
			uid, orig_ret);
		return 0;
	}

	if (orig_ret > 0) {
		unsigned a, b, c, d, f;
		unsigned int s = 0;
		if (sscanf(data->buf, "%x %x %x %x %u %x", &a, &b, &c, &d, &s, &f) >= 5)
			seqno = s;
	}

	n = snprintf(data->buf, data->size, "%x %x %x %x %u %x",
		     0, 0, 0xffffffff, 0xffffffff, seqno, 0);
	if (n < 0 || (size_t)n >= data->size) {
		regs->regs[0] = (unsigned long)-ERANGE;
		pr_info("selinux_hide: ACCESS ret uid=%u ERANGE\n", uid);
		return 0;
	}

	regs->regs[0] = (unsigned long)n;
	pr_info("selinux_hide: ACCESS masked uid=%u len=%d (was orig_ret=%ld seqno=%u)\n",
		uid, n, orig_ret, seqno);
	return 0;
}

static struct kretprobe ksu419_acc_krp = {
	.kp.symbol_name = "sel_write_access",
	.entry_handler = ksu419_acc_entry,
	.handler = ksu419_acc_ret,
	.data_size = sizeof(struct ksu419_acc_entry_data),
	.maxactive = 20,
};
static bool ksu419_acc_kp_reg;

static void ksu419_enable_stage2a(void)
{
	int ret;

	if (ksu419_resolve_live_ksu_type())
		pr_warn("selinux_hide: \"ksu\" type not found yet in live policy\n");
	else {
		WRITE_ONCE(ksu419_ksu_type_ready, true);
		pr_info("selinux_hide: live \"ksu\" domain resolved (type=%u)\n",
			ksu419_ksu_type_value);
	}

	ret = register_kretprobe(&ksu419_ctx_krp);
	if (ret) {
		pr_warn("selinux_hide: kretprobe sel_write_context err: %d\n", ret);
	} else {
		ksu419_ctx_kp_reg = true;
		pr_info("selinux_hide: kretprobe sel_write_context installed\n");
	}

	ret = register_kretprobe(&ksu419_acc_krp);
	if (ret) {
		pr_warn("selinux_hide: kretprobe sel_write_access err: %d\n", ret);
	} else {
		ksu419_acc_kp_reg = true;
		pr_info("selinux_hide: kretprobe sel_write_access installed\n");
	}

	if (ksu419_ctx_kp_reg || ksu419_acc_kp_reg) {
		WRITE_ONCE(ksu_selinux_hide_enabled, true);
		WRITE_ONCE(ksu_selinux_hide_running, true);
		pr_info("selinux_hide: stage 2a active (CONTEXT+ACCESS, masquage reel)\n");
	}
}

static struct delayed_work ksu419_probe_work;
static void ksu419_probe_fn(struct work_struct *w)
{
	int rc = ksu419_build_backup();

	if (rc == -EAGAIN) {
		pr_warn("selinux_hide: no policy load captured yet, retrying in 5s\n");
		schedule_delayed_work(&ksu419_probe_work, 5 * HZ);
	} else if (rc) {
		pr_err("selinux_hide: backup build failed (%d), stopped\n", rc);
	} else {
		pr_info("selinux_hide: stage 1 OK\n");
		ksu419_enable_stage2a();
	}
}

ssize_t my_write_context(struct file *file, char *buf, size_t size)
{
	(void)file; (void)buf; (void)size;
	return -EOPNOTSUPP;
}

ssize_t my_write_access(struct file *file, char *buf, size_t size)
{
	(void)file; (void)buf; (void)size;
	return -EOPNOTSUPP;
}

void __init ksu_selinux_hide_init(void)
{
	pr_info("selinux_hide: 4.19 stage 1+2a (CONTEXT+ACCESS, filtre UID/domaine ksu)\n");
	ksu419_hook_load();
	INIT_DELAYED_WORK(&ksu419_probe_work, ksu419_probe_fn);
	schedule_delayed_work(&ksu419_probe_work, 10 * HZ);
}

void __exit ksu_selinux_hide_exit(void)
{
	cancel_delayed_work_sync(&ksu419_probe_work);
	unregister_kprobe(&ksu419_load_kp);
	if (ksu419_ctx_kp_reg)
		unregister_kretprobe(&ksu419_ctx_krp);
	if (ksu419_acc_kp_reg)
		unregister_kretprobe(&ksu419_acc_krp);
	WRITE_ONCE(ksu_selinux_hide_running, false);
}

void ksu_selinux_hide_drop_backup_if_unused(void)
{
}

void ksu_selinux_hide_handle_second_stage(void)
{
}

void ksu_selinux_hide_handle_post_fs_data(void)
{
}
STUBEOF
python3 - "$KSU_DIR" <<'FIX19' 2>&1 | tee -a "$AUDIT"
import os, sys
ksu = sys.argv[1]
p = os.path.join(ksu, "feature/selinux_hide.c")
c = open(p).read()

ANCHOR = "#if !defined(CONFIG_KSU_SUSFS) || defined(KSU_SUSFS_HAS_NATIVE_SELINUX_HOOKS)"
MARK = "KSU_SELINUX_HIDE_419_GATE"

if MARK not in c:
    idx = c.find(ANCHOR)
    if idx < 0:
        sys.exit("❌ ancre introuvable dans selinux_hide.c (version FinaSU différente ?)")
    head, rest = c[:idx], c[idx:]
    stub_419 = open("/tmp/ksu419_stub.c").read()
    new_c = (head
             + "#include <linux/version.h>\n"
             + "#if LINUX_VERSION_CODE >= KERNEL_VERSION(5, 10, 0)\n"
             + rest
             + "\n#else\n"
             + stub_419
             + "#endif\n")
    open(p, "w").write(new_c)
    print("✅ selinux_hide.c : stage 1+2a (filtre UID/domaine ksu) installé")
else:
    print("ℹ️ selinux_hide.c : déjà corrigé")
FIX19
[ "${PIPESTATUS[0]}" -eq 0 ] || exit 1

# ==================== 4e. FIX 20 : pmd_leaf/pud_leaf manquants (4.19 arm64) ====================
python3 - "$KSU_DIR" <<'FIX20' 2>&1 | tee -a "$AUDIT"
import os, sys
ksu = sys.argv[1]
target = None
for dp, dn, fn in os.walk(ksu):
    for f in fn:
        if not f.endswith('.c'):
            continue
        p = os.path.join(dp, f)
        c = open(p, encoding='utf-8', errors='replace').read()
        if 'unsigned long phys_from_virt(unsigned long addr, int *err)' in c:
            target = p
            break
    if target:
        break

if not target:
    sys.exit("❌ phys_from_virt introuvable (chemin de patch_memory.c différent ?)")

c = open(target, encoding='utf-8', errors='replace').read()
MARK = "KSU_PMD_LEAF_COMPAT_419"
if MARK not in c:
    compat = (
        "\n/* " + MARK + " : ce noyau definit pmd_sect/pud_sect mais pas\n"
        " * pmd_leaf/pud_leaf/p4d_leaf. Sans elles, pmd_bad()/pud_bad()\n"
        " * traitent un mapping par bloc valide comme une erreur, et\n"
        " * phys_from_virt() echoue (-ENOENT) sur toute adresse mappee\n"
        " * par bloc plutot que page par page. */\n"
        "#ifndef pmd_leaf\n"
        "#define pmd_leaf(pmd) pmd_sect(pmd)\n"
        "#endif\n"
        "#ifndef pud_leaf\n"
        "#define pud_leaf(pud) pud_sect(pud)\n"
        "#endif\n"
        "#ifndef p4d_leaf\n"
        "#define p4d_leaf(p4d) (0)\n"
        "#endif\n\n"
    )
    anchor = "unsigned long phys_from_virt(unsigned long addr, int *err)"
    idx = c.find(anchor)
    if idx < 0:
        sys.exit("❌ ancre phys_from_virt perdue au second passage")
    c = c[:idx] + compat + c[idx:]
    open(target, "w", encoding='utf-8').write(c)
    print("✅ %s : pmd_leaf/pud_leaf/p4d_leaf ajoutés" % os.path.relpath(target, ksu))
else:
    print("ℹ️ déjà corrigé")
FIX20
[ "${PIPESTATUS[0]}" -eq 0 ] || exit 1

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
# Le runner nolibc l'inclut => shim minimal. MS_* sont dans uapi/linux/fs.h en 4.19.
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

# Diag : ce que le runner attend réellement de ce header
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

git -C FinaSU diff > "$GITHUB_WORKSPACE/output/finasu-419.patch"
git add -A -- . ':!FinaSU' ':!drivers/kernelsu' ':!out'
git diff --cached > "$GITHUB_WORKSPACE/output/kernel-419.patch"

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
cp out/arch/arm64/boot/Image "$GITHUB_WORKSPACE/output/Image-${VER}"
grep -E " (ksu_handle_|ksu_preinit|ksu_sucompat)" out/System.map | head -20 | tee -a "$AUDIT"

# ==================== 8. KSUD (STRICT FinaSU uniquement) ====================
cd "$GITHUB_WORKSPACE"
if [ -f "$KSU_REPO_ROOT/userspace/ksud/Cargo.toml" ]; then
    KSUD_DIR="$KSU_REPO_ROOT/userspace/ksud"
    KSUD_ROOT="$KSU_REPO_ROOT"
    echo "✅ Utilisation STRICTE du ksud FinaSU (aucun fallback KernelSU-Next)" | tee -a "$AUDIT"
else
    echo "❌ userspace/ksud de FinaSU introuvable — arrêt forcé (pas de fallback KernelSU-Next)"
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
