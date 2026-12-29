# A 端離線 CBMC

[CBMC 6.11.0](https://github.com/diffblue/cbmc/releases/tag/cbmc-6.11.0) 僅供 E04 有界驗證 使用。原始碼採 [BSD 四條款授權](https://github.com/diffblue/cbmc/blob/cbmc-6.11.0/LICENSE)。保留原授權檔，工具不連入產品或交付映像。

從專案根目錄執行下列命令。傳輸腳本由站點提供。[prepare.sh](prepare.sh) 依 [官方發行清單](https://api.github.com/repos/diffblue/cbmc/releases/tags/cbmc-6.11.0) 固定 Ubuntu 24.04 amd64 套件（資產 523196902，73,477,756 B）及 SHA-256。只解出 `./usr/bin/cbmc`。原包與送件檔在 `.local/cbmc-stage/` 合計約 93 MB，重跑會核對既有檔案，摘要不符即停止。

```bash
set -eo pipefail
bash tools/verification/cbmc/prepare.sh a01
COPYFILE_DISABLE=1 tar --format=ustar --uid 0 --gid 0 --uname root --gname root \
  -cf - -C .local/cbmc-stage cbmc-6.11.0-a01/cbmc cbmc-6.11.0-a01/LICENSE \
  cbmc-6.11.0-a01/SHA256SUMS | bash tools/build/remote c put
```

A 依[雙機建置規範](../../../docs/README.md)以非 root 身分解開 tar。三個檔案共 19,470,265 B，計入既有 48 GiB 工作區。送件中斷時將上、下兩段中的 `a01` 改成未用過的兩位數批號，例如 `a02`。已送達的批次直接做下列核驗。

```bash
bash tools/build/remote c sh <<'VERIFY'
cd /work/cbmc-6.11.0-a01
printf '%s  SHA256SUMS\n' bb44de33596ad0d70e50f39f094a2dfa4b5e8db98f61db23632999c7ee99b347 | sha256sum -c -
sha256sum -c SHA256SUMS
test "$(uname -m)" = x86_64
command -v gcc
./cbmc --version | grep -E '^6\.11\.0([[:space:]]|$)'
VERIFY
```

後續以絕對路徑 `/work/cbmc-6.11.0-a01/cbmc` 啟動，沿用 A 的 GCC 預處理器和 C、C++ 執行庫。核驗失敗即停止。執行 E04 時另記錄程式與假設、各項界限、展開斷言、非空性、檢查結果及退出碼。版本核驗只確認工具可啟動。
