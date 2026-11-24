# 课屿 MVP 一键编译：构建网页版学生端，并安装后端依赖。
# 用法（PowerShell，在项目根目录）：
#   .\build.ps1            编译
#   .\build.ps1 -Test      先跑测试再编译
#   .\build.ps1 -Start     编译后直接启动服务
# 若提示“禁止运行脚本”，改用：powershell -ExecutionPolicy Bypass -File .\build.ps1

param([switch]$Test, [switch]$Start)
$ErrorActionPreference = 'Stop'
$root = $PSScriptRoot

# Flutter SDK 位置与国内镜像
$flutterBin = 'C:\src\flutter\bin'
if (-not (Test-Path "$flutterBin\flutter.bat")) { throw "找不到 Flutter SDK：$flutterBin" }
$env:Path = "$flutterBin;$env:Path"
$env:PUB_HOSTED_URL = 'https://pub.flutter-io.cn'
$env:FLUTTER_STORAGE_BASE_URL = 'https://storage.flutter-io.cn'

function Step($name, [scriptblock]$cmd) {
  Write-Host "`n==> $name" -ForegroundColor Cyan
  & $cmd
  if ($LASTEXITCODE -ne 0) { throw "$name 失败（退出码 $LASTEXITCODE）" }
}

Push-Location "$root\api"
try {
  Step '安装后端依赖' { npm install --no-audit --no-fund }
  if ($Test) {
    Step '后端类型检查' { npm run typecheck }
    Step '后端测试' { npm test }
  }
} finally { Pop-Location }

Push-Location "$root\app"
try {
  Step '获取学生端依赖' { flutter pub get }
  if ($Test) {
    Step '学生端静态检查' { flutter analyze }
    Step '学生端测试' { flutter test }
  }
  # --no-web-resources-cdn：渲染引擎从本服务器加载，不走 Google CDN
  Step '构建网页版' { flutter build web --release --no-web-resources-cdn }
} finally { Pop-Location }

Write-Host "`n编译完成：app\build\web" -ForegroundColor Green

if ($Start) {
  Push-Location "$root\api"
  try {
    if (-not (Test-Path 'data\keyu.db')) { Step '导入示例内容' { npm run import -- ..\data\content\sample.json } }
    $ip = (Get-NetIPConfiguration | Where-Object { $_.IPv4DefaultGateway } | Select-Object -First 1).IPv4Address.IPAddress
    if (-not $env:ADMIN_PASSWORD) {
      # 未设置管理密码时随机生成一个，只在本次运行有效
      $env:ADMIN_PASSWORD = -join ((48..57) + (97..122) | Get-Random -Count 10 | ForEach-Object { [char]$_ })
    }
    Write-Host "`n平板 / 手机浏览器打开：http://${ip}:3000" -ForegroundColor Green
    Write-Host "管理页（导入 Excel、看试用数据）：http://${ip}:3000/admin   密码：$env:ADMIN_PASSWORD" -ForegroundColor Green
    Write-Host '按 Ctrl+C 停止服务'
    npm start
  } finally { Pop-Location }
} else {
  Write-Host '启动：cd api; npm run import -- ..\data\content\sample.json（首次）; npm start'
}
