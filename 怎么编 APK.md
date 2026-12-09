# 用 GitHub 免费服务器编出 APK

本机 Smart App Control 拦住了 Flutter 的编译工具，所以改在 GitHub 的服务器上编。
你已经有的东西：这个文件夹里 95 个文件、里面已经放好了 `.github/workflows/build-apk.yml`。
你需要做的：把文件夹传上 GitHub，剩下全自动。

---

## 方法一：网页拖拽（不用装软件，先试这个）

1. **注册/登录 GitHub** → https://github.com/signup
   只需要邮箱，2 分钟。

2. **新建仓库**
   - 右上角 `+` → `New repository`
   - Repository name 填 `minnan-music-app`
   - 选 **Public**（私有仓库也能用，但公开仓库的构建时长不限）
   - **不要**勾选 "Add a README file"
   - 点 `Create repository`

3. **上传文件**
   - 新仓库页面点 `uploading an existing file` 链接
   - 打开本文件夹，**全选所有文件和文件夹**（`android`、`ios`、`lib`、`assets`、`.github`、`pubspec.yaml` 等）
   - 直接拖到网页的上传区域
   - ⚠️ 网页一次最多 100 个文件，本工程 95 个，应该刚好。
     如果提示超限或漏了 `.github` 文件夹（隐藏文件夹常常拖不进去），改用方法二。
   - 底部 `Commit changes`

4. **看它自动编**
   - 仓库顶部点 `Actions` 标签
   - 会看到 `Build APK` 正在跑（黄点转圈），约 4–6 分钟
   - 变绿勾 = 成功

5. **下载 APK**
   - 点进那次成功的构建 → 页面底部 `Artifacts` → 点 `minnan-music-apk`
   - 得到一个 zip，解压出 `app-release.apk`
   - 把这个 apk 发到手机（微信/QQ/数据线都行），点击安装
   - 手机若提示"未知来源"，在弹窗里选"允许来自此来源"

---

## 方法二：GitHub Desktop（文件多、含隐藏文件夹时更稳）

1. 装 **GitHub Desktop**：https://desktop.github.com
2. 打开 → `File` → `Add local repository` → 选本文件夹（`release_project`）
3. 它提示 "not a git repository" 时点 **create a repository**
4. 右上角 `Publish repository` → 取消勾选 "Keep this code private" → 发布
5. 之后同方法一的第 4、5 步

优点：不限文件数，隐藏的 `.github` 文件夹一定会带上。

---

## 如果 Actions 报错

第一次在云端编，可能出现一两处环境差异（本机验证不了这些）。
把报错页面里 `Run flutter build apk --release` 那一段的红色日志复制给我，我改代码再让你重跑。
重跑方法：仓库 `Actions` → 左侧 `Build APK` → 右上 `Run workflow` → 绿色按钮。

---

## 关于签名（说明，不影响你安装）

现在这个 APK 用的是 Flutter 默认的 **debug 签名**，可以直接安装到任何安卓手机。
它的用途是给你自己和朋友试用。

如果以后要正式发布（上应用商店、或者让用户能覆盖升级），需要换成你自己的正式签名证书
（`keytool` 生成 keystore + 在 CI 里配 secrets）。这一步等你确认要发布时再做——
因为 keystore 一旦丢失，同一个 App 就再也无法更新，所以不适合现在随手生成。
