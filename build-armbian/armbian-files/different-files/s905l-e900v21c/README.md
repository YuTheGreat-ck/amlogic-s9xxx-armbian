# 创维 E900V21C（S905L）Armbian 刷机与使用步骤

## 设备信息

| 项目 | 参数 |
|---|---|
| 型号 | 创维 E900V21C（S905L 版，开机前请核对主板芯片丝印） |
| SoC | Amlogic S905L，四核 Cortex-A53 |
| 内存 / 存储 | 1GB DDR3 / 8GB eMMC |
| 网络 | 百兆有线；无线模块视批次而定，本镜像按有线使用 |
| dtb | `meson-gxl-s905l-venz-v10.dtb` |
| u-boot | `u-boot-p212.bin` |
| 主机名 | `E900V21C` |
| 默认账号 / 密码 | `root` / `1234` |

## 1. 准备

- 安卓底包：`android_tv_e900v21c_s905l_android4.4.2.tar.gz`（来自 `ophub/kernel` 的 `tools` Release）
- 工具：Amlogic USB Burning Tool、双公头 USB 线、8GB 以上 U 盘、BalenaEtcher 或 Rufus、SSH 客户端
- 本板型镜像：GitHub Actions 构建产物 `Armbian_*_s905l-e900v21c_*.img.gz`

先用 USB Burning Tool 刷入安卓底包并确认能正常进入桌面，这一步是后续 U 盘启动和写 eMMC 的前提。

## 2. 制作启动 U 盘

```bash
# 解压镜像
gzip -dk Armbian_*_s905l-e900v21c_*.img.gz

# 写盘（把 /dev/sdX 换成实际 U 盘设备，可用 lsblk 确认）
sudo dd if=Armbian_*.img of=/dev/sdX bs=1M status=progress conv=fsync
```

写入后挂载 U 盘的 boot 分区，确认 `uEnv.txt` 中的 dtb 指向本设备：

```bash
sudo mkdir -p /mnt/boot
sudo mount /dev/sdX1 /mnt/boot
grep '^FDT=' /mnt/boot/uEnv.txt
# 应为：FDT=/dtb/amlogic/meson-gxl-s905l-venz-v10.dtb
sync
sudo umount /mnt/boot
```

## 3. 从 U 盘启动并登录

1. U 盘插到靠近电源接口的 USB 口，给盒子上电。
2. 若 eMMC 中已有安卓，开机时连续按遥控器右键进入启动选择；或在安卓中开启 USB 调试后执行：

```bash
adb shell reboot update
```

3. 等待 1–2 分钟，在路由器后台找到盒子的 IP，然后 SSH 登录：

```bash
ssh root@<盒子IP>
# 默认密码 1234，首次登录按提示修改密码
```

## 4. 备份原系统并写入 eMMC

```bash
# 可选但建议：先备份 eMMC 中的安卓底包
armbian-ddbr
# 按提示输入 b 备份

# 写入 eMMC
armbian-install
# 设备列表中选择 E900V21C（ID 116），文件系统选 ext4
```

完成后拔掉 U 盘，断电重启，盒子将直接从 eMMC 启动 Armbian。

## 5. 首次开机自动精简

首次进入系统后，`ophub-trim.service` 会自动执行一次清理，并写入标记 `/etc/.ophub_trimmed`。查看执行结果：

```bash
systemctl status ophub-trim.service --no-pager
cat /root/ophub-trim.log
ls /boot/dtb/amlogic/
apt-mark showhold
```

如需进一步删除无线、蓝牙、声卡、多媒体等内核模块（仅适合纯有线部署，默认关闭）：

```bash
echo 'ENABLE_MODULE_SLIM=yes' > /etc/default/ophub-trim
/usr/local/sbin/ophub-trim.sh
```

## 6. 升级内核

内核包默认被 `apt-mark hold` 锁定，`apt upgrade` 不会动内核。需要升级时：

```bash
# 交互方式：按提示输入 1 授权，输入 2 或直接回车拒绝
armbian-update -k 6.12.23 -u stable

# 非交互方式：先创建一次性授权文件（用后即删）
touch /etc/allow-kernel-update
armbian-update -k 6.12.23 -u stable
```

升级成功后会自动重裁 dtb 并重建 initramfs，日志在 `/root/ophub-retrim.log`。升级前后可用以下命令确认：

```bash
uname -r
apt-mark showhold
cat /root/ophub-retrim.log
```

## 7. 构建本设备镜像

在仓库根目录执行（需先准备好原版 Armbian 镜像）：

```bash
sudo ./rebuild -b s905l-e900v21c -k 6.12.y
```

打包时会自动把 `rootfs/` 复制到镜像根文件系统，产物在 `build/output/images/`。

## 8. 常用检查命令

```bash
ip -brief addr          # 查看有线网卡 IP
df -h /                 # 查看 eMMC 空间
free -h                 # 查看内存
uname -r                # 查看当前内核
hostnamectl             # 查看主机名（应为 E900V21C）
```

## 9. 故障排查

| 现象 | 处理 |
|---|---|
| 拿不到 IP | 重刷安卓底包后重试；用 `ip -brief link` 确认 `eth0` 是否存在 |
| HDMI 黑屏 | 检查 `/mnt/boot/uEnv.txt` 中 `FDT` 是否为 `meson-gxl-s905l-venz-v10.dtb` |
| 写 eMMC 后无法启动 | 用 U 盘启动执行 `armbian-ddbr` 恢复备份，或重刷安卓底包重来 |
| 主板是其他批次（需 115 号配置） | 本镜像不适用，改用 ophub 原版并在 `uEnv.txt` 中指定对应 dtb |
