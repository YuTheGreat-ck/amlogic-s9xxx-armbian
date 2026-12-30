# S905L-E900V21C：精简定制镜像

面向**山东联通创维 E900V21C（Amlogic S905L，1GB RAM / 8GB eMMC / 百兆网口）**的 ophub Armbian 定制板型，基于 [ophub/amlogic-s9xxx-armbian](https://github.com/ophub/amlogic-s9xxx-armbian) fork。相关机型讨论见 [issue #2375](https://github.com/ophub/amlogic-s9xxx-armbian/issues/2375) 与 [issue #2341](https://github.com/ophub/amlogic-s9xxx-armbian/issues/2341)。

## 与原版的区别

| 项目 | ophub 原版 | 本定制版 |
|---|---|---|
| `model_database.conf` 第 116 行 | `MG101,Mibox-4,E900V21C,XiaoMI-4C`，board 为 `s905l-mg101` | 仅保留 `E900V21C`，board 为 `s905l-e900v21c` |
| dtb / u-boot | `meson-gxl-s905l-venz-v10.dtb` + `u-boot-p212.bin` | **相同**，写 eMMC 支持（`yes`）与 `uEnv.txt` 也相同 |
| 板型覆盖层 | 无专属 `different-files` 目录 | 新增 `s905l-e900v21c/rootfs`，固定主机名 `E900V21C` |
| 首次启动 | 完整 ophub 镜像 | 一次性自动精简（删编译链、测试工具、固件、多余 dtb 等） |
| 内核升级 | `armbian-update` 可直接换内核 | 内核包默认 `apt-mark hold` 锁定，升级需明确授权，升级后自动重裁 dtb 并重建 initramfs |
| 构建流程 | `uses: ophub/amlogic-s9xxx-armbian@main` | 三个工作流统一改为 `uses: ./`，使用本地定制文件 |

## 目录结构

```text
s905l-e900v21c/
├── README.md                                   # 本文件
└── rootfs/
    ├── etc/
    │   ├── hostname                            # E900V21C
    │   ├── hosts
    │   └── systemd/system/
    │       ├── ophub-trim.service               # 首次开机一次性清理服务
    │       └── multi-user.target.wants/
    │           └── ophub-trim.service -> ../ophub-trim.service
    └── usr/local/sbin/
        ├── armbian-update                      # 内核锁定 + 授权升级包装器
        ├── ophub-trim.sh                       # 首次开机精简脚本
        └── ophub-retrim.sh                     # 内核升级后重裁脚本
```

## 构建镜像

在 GitHub Actions 中选择 `Armbian` 工作流，板型选 `s905l-e900v21c`；或在满足构建要求的 Linux 环境中，准备好原版镜像后执行：

```sh
sudo ./rebuild -b s905l-e900v21c -k 6.12.y
```

打包时 `rebuild` 会把本目录下的 `rootfs/` 自动复制到镜像根文件系统，选择其他 board 不会包含本配置。

## 首次启动行为

`ophub-trim.service` 在 `multi-user.target` 阶段执行一次，完成后写入 `/etc/.ophub_trimmed`，日志为 `/root/ophub-trim.log`。主要清理内容：

- **编译工具链**：`build-essential`、`gcc/g++`、`make`、`dkms`、`device-tree-compiler`、`libc6-dev`、`linux-libc-dev` 等
- **测试/调优工具**：`iperf3`、`iozone3`、`stress`、`fping`、`vnstat`、`smartmontools`、`hdparm`、`iotop`、`mc`、`screen` 等（保留 `pv`、`expect`，`armbian-config` 依赖）
- **无头设备无用组件**：Plymouth 开机动画与字体、zsh（root shell 切回 bash）、`locales`、`aptitude`、`openvpn`、`nfs-common`、`rpcbind`、`unattended-upgrades`、`bluez`/`bluetooth`（保留 `wpasupplicant`、`iw`、`rfkill`、`wireless-regdb` 等 NetworkManager 依赖）
- **文件级清理**：博通 / RTW89 / AIC / Intel 等无线固件、`/usr/share/doc`、`/usr/share/man`、非英文 locale；`/boot/dtb/amlogic` 下仅保留 `meson-gxl-s905l-venz-v10.dtb`
- 重建 initramfs，对内核包执行 `apt-mark hold`，主机名设为 `E900V21C`

## 内核升级与授权

镜像内 `/usr/local/sbin/armbian-update` 优先级高于 `/usr/sbin/armbian-update`，用于防止误升级内核导致 dtb 或驱动失配：

```sh
# 交互授权（默认选 2 拒绝）
armbian-update -k 6.12.23 -u stable

# 自动化场景：先创建授权文件，再执行（一次性，用后即删）
touch /etc/allow-kernel-update
armbian-update -k 6.12.23 -u stable
```

脚本会在升级前临时 `unhold`，升级后无论成功与否都重新 `hold`；升级成功时调用 `/usr/local/sbin/ophub-retrim.sh <新内核版本>`，自动重裁 dtb、可选精简模块并重建 initramfs。重裁日志为 `/root/ophub-retrim.log`。

## 可选：深度精简内核模块

默认关闭（只精简软件包与固件，不动内核模块）。如需删除无线 / 蓝牙 / staging / media / infiniband / sound 模块以进一步省空间，在盒子上创建配置文件后重启或手动执行脚本：

```sh
printf 'ENABLE_MODULE_SLIM=yes\n' > /etc/default/ophub-trim
/usr/local/sbin/ophub-trim.sh
```

`ophub-trim.service` 和 `ophub-retrim.sh` 都会读取 `/etc/default/ophub-trim`。注意：此操作会移除无线、蓝牙、声卡与多媒体驱动，仅适合纯有线、无音视频外设的部署场景。

## 已检测并修复的问题

1. `build-armbian-arm64-server-image.yml` 中 `uses: ./` 后仍保留指向不存在目录的 `_actions/.../build` 软链且无容错，导致 `Download Armbian source code` 步骤失败。已补 `2>/dev/null || true`。
2. `build-armbian-using-releases-files.yml` 仍调用 `uses: ophub/amlogic-s9xxx-armbian@main`，使定制文件全部失效；且从 `${{ github.repository }}` 查询 `-trunk_` 基础镜像，fork 本身无此类 Release 导致必然失败。已改为 `uses: ./`，并将查询源指向 `ophub/amlogic-s9xxx-armbian`。
3. `ophub-trim.service` 未向脚本传递 `ENABLE_MODULE_SLIM`，导致文档中的可选深度精简实际无法生效。已增加 `EnvironmentFile=-/etc/default/ophub-trim`，两个脚本也会主动读取该文件。
4. `ophub-retrim.sh` 用 `sort -V | tail -n1` 猜测"最新内核"，在多内核共存或降级时会精简错误内核的模块。现由 `armbian-update` 对比升级前后的 `/lib/modules` 传入新内核版本，并回退到当前运行内核。

## 风险与回退

- 首次精简不可逆，且移除了编译工具链；后续编译 DKMS 模块或自行安装依赖时需先补装 `build-essential` 等包。
- 内核被 `apt-mark hold` 锁定，`apt upgrade` 不会自动升级内核，请走上述授权流程。
- 只保留单一 dtb，仅适用于 E900V21C 对应的 `meson-gxl-s905l-venz-v10.dtb` 板型；若主板批次不同（例如需要 115 号 `meson-gxl-s905l3b-m302a.dtb`），请勿使用本定制镜像，改用 ophub 原版并在 `uEnv.txt` 中指定正确 dtb。
- 本 fork 相对 ophub 上游存在落后提交，上游修复需手动同步。
