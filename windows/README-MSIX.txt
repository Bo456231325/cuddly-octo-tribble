晶体单形 3D 图鉴 —— 原生离线 MSIX · 构建与提交说明
============================================================

一、这套东西解决什么问题

商店里现在上架的 1.0.1.0 是一个「PWA 宿主包」：安装包里没有页面，启动后去加载
https://bo456231325.github.io/cuddly-octo-tribble/ ，内容实际缓存在 Edge 的 PWA 缓存里。
所以 GitHub 上更新了网页，商店版仍然显示旧版；没联网、或 github.io 解析失败时，
新电脑第一次打开就直接报「无法打开」。

本目录给出的是原生 Windows 桌面 MSIX：
- WinForms + WebView2 外壳，页面文件全部打进安装包（www 子目录），完全离线；
- 不再依赖 GitHub Pages，也不再注册 Service Worker；
- 沿用商店现有身份，可覆盖更新：
    Name       = ZBo.3D
    Publisher  = CN=2F063006-41D8-4813-8F90-78BD97F62E98
    App Id     = App
    Version    = 1.1.0.0（必须大于已上架的 1.0.1.0）
- 目标系统 Windows 10 2004（19041）及以上，x64。

二、把文件放进 GitHub 仓库

仓库根目录最终应是这样（windows 和 .github 都在根目录下）：

  index.html
  manifest.webmanifest
  privacy.html
  icons/
  windows/
    build-msix.ps1
    make-assets.ps1
    README-MSIX.txt
    CrystalAtlas/
    Package/
  .github/
    workflows/
      build-msix.yml

网页端操作：
1. 解压本压缩包。
2. 打开仓库首页 → Add file → Upload files。
3. 把解压出来的 windows 文件夹和 .github 文件夹一起拖进上传区域
   （浏览器会保留子目录结构，不要只拖单个文件）。
4. 填提交说明，Commit。

三、云端构建

1. 进入仓库 Actions 页，左侧选 "Build MSIX"。
2. 上传这些文件会自动触发一次构建；若没有触发，点 "Run workflow"。
3. 等 3~6 分钟，打开成功的运行记录，页面底部 Artifacts 下载 CrystalAtlas-MSIX。
4. 解压得到：
     CrystalAtlas_1.1.0.0_x64.msix    ← 上传商店用这个
     CrystalAtlas-test.cer            ← 本机试装时信任证书用

四、本机试装（可选，建议先做一次）

1. 双击 CrystalAtlas-test.cer → 安装证书 → 本地计算机 → 放入「受信任人」。
2. 双击 CrystalAtlas_1.1.0.0_x64.msix 安装。
3. 断网打开，确认 47 个模型、对称要素、投影、文字都正常。

五、提交商店

1. Partner Center → 该应用 → 新建提交（更新）。
2. 「包」页上传 CrystalAtlas_1.1.0.0_x64.msix。
3. 重点观察包验证是否接受「PWA 宿主包 → 原生包」的替换。
   如有报错，把错误码原文发我，再决定是否调整清单。
4. 「商店列表」中把类似「首次打开需要联网加载一次，之后由离线缓存提供支持」
   的句子改为「完全离线运行，无需联网」。
5. 截图如无变化可沿用。
6. 提交审核。

六、以后更新内容

1. 改完 index.html 等文件后，把 windows/Package/AppxManifest.xml 里的 Version 改大
   （例如 1.1.1.0），或者构建时传 -Version 1.1.1.0。
2. 推送到 GitHub 后 Actions 会自动重新打包，下载新包上传即可。
   商店要求每次提交的版本号必须大于上一次。

七、构建参数（本机装有 .NET SDK 8 + Windows SDK 时可用）

  .\windows\build-msix.ps1                   不签名，产出可直接上传商店的包
  .\windows\build-msix.ps1 -SelfSign         生成测试证书并签名（CI 默认）
  .\windows\build-msix.ps1 -Version 1.2.0.0  指定版本号

说明：商店接受未签名或自签名包，认证通过后会用微软证书重新签名，
不需要购买代码签名证书。

八、环境要求

- 构建机：.NET SDK 8、Windows 10/11 SDK（GitHub Actions 的 windows-latest 自带）。
- 运行机：WebView2 Runtime。Windows 10/11 一般随 Edge 自带；缺失时程序会弹窗提示。
- 安装包内的 www 目录只读，WebView2 的用户数据放在
  %LOCALAPPDATA%\ZBo.CrystalAtlas\WebView2，卸载应用不会自动清理，属正常现象。
