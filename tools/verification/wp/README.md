# A 端離線 Frama-C WP

E03 使用 [Frama-C WP](https://www.frama-c.com/fc-plugins/wp.html)、Why3 和 Z3。Ubuntu Noble 的 `frama-c-base_20220511-manganese-5build7` 缺少 WP 外掛，因此選用[含原生 WP 的 Debian 12 amd64 套件](https://packages.debian.org/bookworm/amd64/frama-c-base/filelist)。保留 A 原有的 Ubuntu 24.04 建置映像。這些工具只供驗證，不連入產品。

## 首次送件

從專案根目錄執行。以下指令用到站點自備的傳輸腳本，介面見[驗證流程](../../../docs/README.md)。已有該批次時直接做下節的自測。若送件失敗，保留失敗紀錄，選未用過的兩位數批號重送，並在 A 的建置腳本載入環境前把 `COREFLOCK_WP_BATCH` 設為同一批號。

```bash
set -eo pipefail
bash tools/verification/wp/prepare.sh 01
bash tools/verification/wp/prepare.sh 01 tar | bash tools/build/remote c put
```

[prepare.sh](prepare.sh) 逐一核對來源、長度與 SHA-256，只封裝指定的 15 個包和 4 份清單，合計 102,473,145 B。Mac 存在 `.local/wp-stage/`，A 存在受限的 `/work/wp-{bookworm,ocaml,kernel,base}-01/`，計入既有 48 GiB。每次執行 [env.sh](env.sh) 都在 A 核對四份清單的固定摘要及包內容，透過 `dpkg-deb -x` 解至容器內私有暫存目錄，佔用既有 1,536 MiB 的 `/tmp` 限額。容器退出即釋放。全程不執行安裝腳本，不改系統配置。

## 工具自測

下面的 ACSL 命題只測 WP 呼叫 Z3。A 的實測結果為 `typed_lemma_plugin_test : Valid`，Z3 完成 1 項，總計 1/1。產品的每個契約仍須獨立核驗。建置腳本在同一個 Bash 工作階段中只需 `source tools/verification/wp/env.sh` 一次。

```bash
set -eo pipefail
{
  cat tools/verification/wp/env.sh
  cat <<'CHECK'
cd "$wp_root"
printf '%s\n' '/*@ lemma plugin_test: \forall integer x,y; (x-y)*(x-y) >= 0; */' > wp-probe.c
frama-c -machdep x86_64 -wp -wp-rte -wp-prover z3 wp-probe.c | tee wp-probe.log
grep -F '[Z3 4.8.12] Goal typed_lemma_plugin_test : Valid' wp-probe.log
grep -E 'Proved goals:[[:space:]]+1 / 1$' wp-probe.log
CHECK
} | bash tools/build/remote c sh
```

## 來源與版本

首次選版以 `gpgv` 核對 [Bookworm InRelease](https://deb.debian.org/debian/dists/bookworm/InRelease) 的 Debian 12 歸檔及發行簽章，核對 [amd64 套件索引](https://deb.debian.org/debian/dists/bookworm/main/binary-amd64/Packages.xz) 與簽署清單相符。2026-07-11 的索引 SHA-256 為 `9e0b5aabb2465b3d2e7a7fe27f9913846277833f7a2826e7767acccff5b588c5`。重建使用腳本內固定的套件路徑及摘要。替換版本須重新核對簽名、清單、授權、空間與受影響的證明。

| 元件 | 版本 | 主體授權 |
|---|---|---|
| Frama-C / WP | 20220511-manganese-3+b4，執行檔顯示 25.0-beta | LGPL-2.1 |
| Why3 與 OCaml 介面 | 1.5.1-1+b2 | LGPL-2.1 |
| Z3 | 4.8.12-3.1 | Expat |
| OCaml 基礎與外掛相依 | 4.13.1-4 及腳本列出的 10 個套件 | 依包而異，含 LGPL 與連結例外、findlib、MIT、BSD 和 GPL |

各套件的完整授權及例外隨原包保留，載入後見 `$wp_root/usr/share/doc/<套件名>/copyright`。Why3 1.5.1 的子命令找尋系統安裝路徑，這裡使用私有設定檔，指定已核對的庫目錄、資料目錄與 Z3 路徑。
