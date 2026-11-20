param([string]$KxRoot = $env:KXBUILD_HOME)
$ErrorActionPreference = 'Stop'
$env:MIMALLOC_DISABLE_REDIRECT = '1'
$src = (Resolve-Path "$PSScriptRoot/../native/rules").Path
$out = [IO.Directory]::CreateDirectory("$PSScriptRoot/../build/ios-rules").FullName
$clang = (Get-Command clang.exe).Source
$sdk = "$KxRoot/Developer/Platforms/iPhoneOS.platform/Developer/SDKs/iPhoneOS.sdk"
$lua = "$out/lua-5.4.8/src"
$js = "$out/quickjs-0.18.0"
foreach ($archive in 'lua-5.4.8', 'quickjs-0.18.0') {
    tar -xf "$src/$archive.tar.gz" -C $out
    if ($LASTEXITCODE) { throw "Extraction failed for $archive" }
}
$omit = 'lua','luac','linit','liolib','loslib','loadlib','ldblib','lcorolib','lmathlib','lutf8lib'
$files = @(Get-ChildItem "$lua/*.c" | Where-Object BaseName -notin $omit | ForEach-Object FullName)
$files += @("$js/quickjs.c","$js/libunicode.c","$js/libregexp.c","$js/dtoa.c","$src/rules.c","$src/js_rules.c")
$objects = foreach ($file in $files) {
    $obj = "$out/$([IO.Path]::GetFileNameWithoutExtension($file)).o"
    & $clang -target arm64-apple-ios15.0 -isysroot $sdk -std=gnu11 -O2 -DQUICKJS_NG_BUILD "-I$lua" "-I$js" -c $file -o $obj
    if ($LASTEXITCODE) { throw "Compile failed for $file" }
    $obj
}
& (Join-Path (Split-Path $clang) 'llvm-ar.exe') rcs "$out/libquiz_rules.a" @objects
if ($LASTEXITCODE) { throw 'Archive failed' }
