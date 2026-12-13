# Windows x64 only. This is the ONLY network-dependent step; the launcher never downloads.
$ErrorActionPreference='Stop'
$ProgressPreference='SilentlyContinue'
[Net.ServicePointManager]::SecurityProtocol=[Net.SecurityProtocolType]::Tls12
$root=Split-Path -Parent $PSScriptRoot
$runtime=Join-Path $root 'runtime'
$cache=Join-Path $root 'downloads'
$stage=Join-Path $root ('runtime-stage-'+[Guid]::NewGuid().ToString('N'))
$neoVersion='5.26.35'; $gephiVersion='0.11.3'; $jdkVersion='21.0.8_9'
$utf8=[Text.UTF8Encoding]::new($false)
[Console]::InputEncoding=$utf8
[Console]::OutputEncoding=$utf8
$OutputEncoding=$utf8
$logDir=Join-Path $root ('prepare-logs\'+(Get-Date -Format 'yyyyMMdd-HHmmss')+'-'+$PID)
New-Item -ItemType Directory -Force -Path $logDir | Out-Null
$mainLog=Join-Path $logDir 'prepare.log'
function Say($s){
    $line='[{0}] {1}' -f (Get-Date -Format 'HH:mm:ss'),$s
    Write-Host $line
    [IO.File]::AppendAllText($mainLog,$line+[Environment]::NewLine,$utf8)
}
function QuoteArg([string]$s){
    if($s.Contains('"')){throw 'Invalid quote in native argument'}
    return '"'+$s+'"'
}
# Do not use the PowerShell 5.1 native-command pipeline: preserve stderr, exact exit code, and UTF-8 stdout separately.
function RunNative([string]$label,[string]$exe,[string]$arguments,[string[]]$inputLines=@(),[int]$timeoutMs=180000){
    $psi=New-Object Diagnostics.ProcessStartInfo
    $psi.FileName=$exe; $psi.Arguments=$arguments
    $psi.UseShellExecute=$false; $psi.CreateNoWindow=$true
    $psi.RedirectStandardInput=$true; $psi.RedirectStandardOutput=$true; $psi.RedirectStandardError=$true
    $psi.StandardOutputEncoding=$utf8; $psi.StandardErrorEncoding=$utf8
    $p=[Diagnostics.Process]::Start($psi)
    $stdoutTask=$p.StandardOutput.ReadToEndAsync(); $stderrTask=$p.StandardError.ReadToEndAsync()
    $timedOut=$false; $writeError=$null
    try {
        try {foreach($line in $inputLines){$p.StandardInput.WriteLine($line)}; $p.StandardInput.Flush()} catch {$writeError=$_.Exception.Message} finally {try{$p.StandardInput.Close()}catch{}}
        if(-not $p.WaitForExit($timeoutMs)){$timedOut=$true; $p.Kill(); $p.WaitForExit()}
        $out=$stdoutTask.GetAwaiter().GetResult(); $err=$stderrTask.GetAwaiter().GetResult()
        $code=$p.ExitCode
        $outFile=Join-Path $logDir ($label+'.stdout.log'); $errFile=Join-Path $logDir ($label+'.stderr.log')
        [IO.File]::WriteAllText($outFile,$out,$utf8); [IO.File]::WriteAllText($errFile,$err,$utf8)
        foreach($line in ($out -split '\r?\n')){if($line.Trim() -and -not $line.StartsWith('EG:')){Say ($label+' STDOUT: '+$line)}}
        foreach($line in ($err -split '\r?\n')){if($line.Trim()){Say ($label+' STDERR: '+$line)}}
        Say ($label+' exit code: '+$code)
        if($writeError){Say ($label+' stdin: '+$writeError)}
        if($timedOut){throw ($label+' timed out; see '+$logDir)}
        return [pscustomobject]@{ExitCode=$code;Stdout=$out;Stderr=$err;OutputFile=$outFile;ErrorFile=$errFile}
    } finally {if(-not $p.HasExited){try{$p.Kill();$p.WaitForExit()}catch{}};$p.Dispose()}
}
function Fetch($url,$dest,$checksumUrl,$algorithm){
    if (Test-Path -LiteralPath $dest) {Say ('CACHE '+[IO.Path]::GetFileName($dest))} else {
        Say ('DOWNLOAD '+$url)
        $tmp=$dest+'.partial'; Invoke-WebRequest -UseBasicParsing -Uri $url -OutFile $tmp -TimeoutSec 900; Move-Item -LiteralPath $tmp -Destination $dest -Force
    }
    $hashFile=$dest+'.'+$algorithm.ToLowerInvariant()
    if(-not (Test-Path -LiteralPath $hashFile)){Invoke-WebRequest -UseBasicParsing -Uri $checksumUrl -OutFile $hashFile -TimeoutSec 60}
    $size=if($algorithm -eq 'SHA256'){64}else{40}
    $match=[regex]::Match([IO.File]::ReadAllText($hashFile),'(?i)\b[0-9a-f]{'+$size+'}\b')
    if(-not $match.Success){throw ('Invalid official checksum: '+$checksumUrl)}
    $actual=(Get-FileHash -LiteralPath $dest -Algorithm $algorithm).Hash
    if($actual -ne $match.Value){throw ('Hash mismatch: '+$dest+'; remove the cached file and retry.')}
    Say ('VERIFIED '+[IO.Path]::GetFileName($dest)+' '+$algorithm+' '+$actual)
}
function Unpack($archive,$target,$marker){
    $tmp=$target+'-unpack'; Expand-Archive -LiteralPath $archive -DestinationPath $tmp
    $dirs=@(Get-ChildItem -LiteralPath $tmp -Directory | Where-Object {Test-Path -LiteralPath (Join-Path $_.FullName $marker)})
    if($dirs.Count -ne 1){throw ('Unexpected archive structure: '+$archive)}
    Move-Item -LiteralPath $dirs[0].FullName -Destination $target
    Remove-Item -LiteralPath $tmp -Recurse -Force
}
try {
    Say ('Diagnostics directory: '+$logDir)
    if(-not [Environment]::Is64BitOperatingSystem -or $env:PROCESSOR_ARCHITECTURE -notmatch 'AMD64'){throw 'Windows x64 is required.'}
    if(Test-Path -LiteralPath $runtime){throw 'runtime already exists. Move it aside before preparing a new runtime.'}
    New-Item -ItemType Directory -Force -Path $cache,$stage | Out-Null
    $jdkName='OpenJDK21U-jdk_x64_windows_hotspot_'+$jdkVersion+'.zip'
    $jdkUrl='https://github.com/adoptium/temurin21-binaries/releases/download/jdk-21.0.8%2B9/'+$jdkName
    $neoName='neo4j-community-'+$neoVersion+'-windows.zip'; $neoUrl='https://dist.neo4j.org/'+$neoName
    $gephiName='gephi-toolkit-'+$gephiVersion+'-all.jar'; $gephiUrl='https://repo.maven.apache.org/maven2/org/gephi/gephi-toolkit/'+$gephiVersion+'/'+$gephiName
    Fetch $jdkUrl (Join-Path $cache $jdkName) ($jdkUrl+'.sha256.txt') SHA256
    Fetch $neoUrl (Join-Path $cache $neoName) ($neoUrl+'.sha256') SHA256
    Fetch $gephiUrl (Join-Path $cache $gephiName) ($gephiUrl+'.sha1') SHA1
    Say 'Extracting portable Java and Neo4j distribution (licenses retained).'
    Unpack (Join-Path $cache $jdkName) (Join-Path $stage 'jdk') 'bin\java.exe'
    Unpack (Join-Path $cache $neoName) (Join-Path $stage 'neo4j') 'lib'
    New-Item -ItemType Directory -Path (Join-Path $stage 'gephi'),(Join-Path $stage 'classes-neo'),(Join-Path $stage 'classes-gephi') | Out-Null
    Copy-Item -LiteralPath (Join-Path $cache $gephiName) -Destination (Join-Path $stage 'gephi\gephi-toolkit.jar')
    $javac=Join-Path $stage 'jdk\bin\javac.exe'; $java=Join-Path $stage 'jdk\bin\java.exe';$neoLib=Join-Path $stage 'neo4j\lib\*';$gephiJar=Join-Path $stage 'gephi\gephi-toolkit.jar'
    Say 'Compiling real engine adapters.'
    $compileNeo=RunNative 'compile-neo4j' $javac ('-proc:none -encoding UTF-8 -cp '+(QuoteArg $neoLib)+' -d '+(QuoteArg (Join-Path $stage 'classes-neo'))+' '+(QuoteArg (Join-Path $PSScriptRoot 'neo4j\NeoBridge.java')))
    if($compileNeo.ExitCode -ne 0){throw 'Neo4j compilation failed'}
    $compileGephi=RunNative 'compile-gephi' $javac ('-proc:none -encoding UTF-8 -cp '+(QuoteArg $gephiJar)+' -d '+(QuoteArg (Join-Path $stage 'classes-gephi'))+' '+(QuoteArg (Join-Path $PSScriptRoot 'gephi\GephiBridge.java')))
    if($compileGephi.ExitCode -ne 0){throw 'Gephi compilation failed'}
    # Verify both real engines before calling the bundle complete. No mock services.
    $db=Join-Path $stage 'smoke-db';$layout=Join-Path $stage 'smoke-layout.gexf'
    try {
        Say 'Testing embedded Neo4j seed and shortestPath via Cypher.'
        $neoCp=(Join-Path $stage 'classes-neo')+';'+$neoLib
        $commands=@('{"op":"health"}','{"op":"graph"}','{"op":"path","start":"ohm","end":"buck","directed":false,"kind":"all"}','{"op":"quit"}')
        $neoArgs='-Xms128m -Xmx768m -Dfile.encoding=UTF-8 --add-opens=java.base/java.nio=ALL-UNNAMED --add-opens=java.base/java.io=ALL-UNNAMED --add-opens=java.base/sun.nio.ch=ALL-UNNAMED --add-opens=java.base/java.lang=ALL-UNNAMED -cp '+(QuoteArg $neoCp)+' NeoBridge '+(QuoteArg (Join-Path $PSScriptRoot 'data\graph.json'))+' '+(QuoteArg $db)
        $neoRun=RunNative 'neo4j' $java $neoArgs $commands 180000
        $responses=@(); $labels=@('startup','health','graph','path')
        foreach($line in ($neoRun.Stdout -split '\r?\n')){
            if(-not $line.StartsWith('EG:')){continue}
            $index=$responses.Count
            $label=if($index -lt $labels.Count){$labels[$index]}else{'extra'}
            try{$r=ConvertFrom-Json -InputObject $line.Substring(3) -ErrorAction Stop}catch{throw ('Invalid Neo4j JSON response '+$label+': '+$_.Exception.Message)}
            $responses+=,$r
            if($r.ok -eq $true){Say ('Neo4j '+$label+' -> OK')}else{Say ('Neo4j '+$label+' -> ERROR: '+$r.error)}
        }
        if($neoRun.ExitCode -ne 0){throw ('Neo4j process failed, exit code '+$neoRun.ExitCode+'; see neo4j.stderr.log')}
        if($responses.Count -ne 4){throw ('Neo4j returned '+$responses.Count+' protocol messages; expected startup, health, graph, path (4). See neo4j.stdout.log')}
        for($i=0;$i -lt 4;$i++){if($responses[$i].ok -ne $true){throw ('Neo4j '+$labels[$i]+' failed: '+$responses[$i].error)}}
        if($responses[0].mode -ne 'neo4j' -or $responses[0].nodes -ne 165 -or $responses[0].edges -ne 289){throw 'Neo4j seed assertion failed'}
        # Health response is index 1; graph response is index 2. They have distinct schemas.
        if($responses[1].data.mode -ne 'neo4j' -or $responses[1].data.status -ne 'ok'){throw 'Neo4j health assertion failed'}
        if(@($responses[2].data.nodes).Count -ne 165 -or @($responses[2].data.edges).Count -ne 289 -or @($responses[2].data.categories).Count -ne 12){throw 'Neo4j graph assertion failed'}
        if(@($responses[3].data.edges).Count -ne 3 -or @($responses[3].data.nodes).Count -ne 4 -or $responses[3].data.nodes[0] -ne 'ohm' -or $responses[3].data.nodes[-1] -ne 'buck'){throw 'Neo4j shortestPath assertion failed'}
        Say 'PASS Neo4j: 165 formulas, 289 relationships, 12 categories, 3-hop Cypher path.'
        Say 'Testing Gephi Toolkit: official ForceAtlas2 and GEXF output.'
        $gephiCp=(Join-Path $stage 'classes-gephi')+';'+$gephiJar
        $gephiArgs='-Xmx768m -Dfile.encoding=UTF-8 -Djava.awt.headless=true --add-opens=java.base/java.net=ALL-UNNAMED -cp '+(QuoteArg $gephiCp)+' GephiBridge '+(QuoteArg (Join-Path $PSScriptRoot 'gephi\graph.gexf'))+' '+(QuoteArg $layout)
        $gephiRun=RunNative 'gephi' $java $gephiArgs @() 180000
        if($gephiRun.ExitCode -ne 0 -or -not(Test-Path -LiteralPath $layout)){throw 'Gephi smoke test failed; see gephi.stderr.log'}
        [xml]$xml=[IO.File]::ReadAllText($layout)
        if($xml.SelectNodes("//*[local-name()='node']").Count -ne 165 -or $xml.SelectNodes("//*[local-name()='edge']").Count -ne 289 -or $xml.SelectNodes("//*[local-name()='position']").Count -ne 165){throw 'Gephi graph/position assertion failed'}
        Say 'PASS Gephi: 165 positions and 289 relationships.'
    } finally {
        if(Test-Path -LiteralPath $db){
            try {
                foreach($file in @(Get-ChildItem -LiteralPath $db -Recurse -File -Filter '*.log' -ErrorAction SilentlyContinue)){
                    # Keep diagnostics outside the disposable runtime and offline ZIP.
                    if($file.Name -in @('debug.log','neo4j.log','security.log','query.log')){
                        $relative=$file.FullName.Substring($db.Length+1) -replace '[\\/:]','-'
                        Copy-Item -LiteralPath $file.FullName -Destination (Join-Path $logDir ('db-'+$relative)) -Force
                    }
                }
            }catch{Say ('WARN database log copy: '+$_.Exception.Message)}
        }
        foreach($item in @($db,$layout)){if(Test-Path -LiteralPath $item){try{Remove-Item -LiteralPath $item -Recurse -Force}catch{Say ('WARN smoke cleanup: '+$_.Exception.Message)}}}
    }
    # Offline Persian font assets from the pinned upstream OFL release (no system font installation).
    Say 'Downloading Vazirmatn 33.003 font assets and OFL license.'
    $fontDir=Join-Path $stage 'fonts';New-Item -ItemType Directory -Path $fontDir|Out-Null
    $fontBase='https://raw.githubusercontent.com/rastikerdar/vazirmatn/v33.003/'
    foreach($name in @('Regular','Bold')){
        $file='Vazirmatn-'+$name+'.woff2';$dest=Join-Path $fontDir $file;$cached=Join-Path $cache $file
        if(-not(Test-Path -LiteralPath $cached)){Invoke-WebRequest -UseBasicParsing -Uri ($fontBase+'fonts/webfonts/'+$file) -OutFile $cached -TimeoutSec 60}
        Copy-Item -LiteralPath $cached -Destination $dest
        $bytes=[IO.File]::ReadAllBytes($dest)
        if($bytes.Length -lt 1000 -or [Text.Encoding]::ASCII.GetString($bytes,0,4) -ne 'wOF2'){throw ('Invalid font file: '+$file)}
    }
    $ofl=Join-Path $cache 'Vazirmatn-OFL.txt';if(-not(Test-Path -LiteralPath $ofl)){Invoke-WebRequest -UseBasicParsing -Uri ($fontBase+'OFL.txt') -OutFile $ofl -TimeoutSec 60}
    Copy-Item -LiteralPath $ofl -Destination (Join-Path $fontDir 'OFL.txt')
    $manifest=@{neo4j=$neoVersion;gephi=$gephiVersion;jdk=$jdkVersion;platform='windows-x64';engineSmokeTest='passed';built=(Get-Date).ToString('o');archives=@(Get-ChildItem -LiteralPath $cache -File | Where-Object {$_.Name -in @($jdkName,$neoName,$gephiName)} | ForEach-Object {@{name=$_.Name;sha256=(Get-FileHash $_.FullName -Algorithm SHA256).Hash}})}
    $manifest | ConvertTo-Json -Depth 6 | Set-Content -LiteralPath (Join-Path $stage 'manifest.json') -Encoding UTF8
    # Build the archive from the tested staging tree. Publish only after successful compression.
    $final=Join-Path (Split-Path -Parent $root) 'ElectroGraph-v2.8-Offline-Complete.zip'
    if(Test-Path -LiteralPath $final){$final=Join-Path (Split-Path -Parent $root) ('ElectroGraph-v2.8-Offline-Complete-'+(Get-Date -Format 'yyyyMMdd-HHmmss')+'-'+$PID+'.zip')}
    $partial=$final+'.partial'
    Add-Type -AssemblyName System.IO.Compression.FileSystem
    Add-Type -AssemblyName System.IO.Compression
    Say ('Compressing verified offline package: '+$final)
    try {
        $zip=[IO.Compression.ZipFile]::Open($partial,[IO.Compression.ZipArchiveMode]::Create)
        try {
            $include=@('ElectroGraph-Portable.bat','Prepare-Offline-Package.bat','README.md','README-fa.md','LICENSE','.gitignore')
            foreach($file in @(Get-ChildItem -LiteralPath $root -File -Force | Where-Object {$_.Name -in $include})){
                [IO.Compression.ZipFileExtensions]::CreateEntryFromFile($zip,$file.FullName,('ElectroGraph/'+$file.Name),[IO.Compression.CompressionLevel]::Optimal)|Out-Null
            }
            foreach($folder in @('source','runtime')){
                $base=if($folder -eq 'runtime'){$stage}else{Join-Path $root $folder}
                foreach($file in (Get-ChildItem -LiteralPath $base -File -Recurse -Force)){
                    $relative=$folder+'/'+$file.FullName.Substring($base.Length+1).Replace('\','/')
                    [IO.Compression.ZipFileExtensions]::CreateEntryFromFile($zip,$file.FullName,('ElectroGraph/'+$relative),[IO.Compression.CompressionLevel]::Optimal)|Out-Null
                }
            }
        }finally{$zip.Dispose()}
        Move-Item -LiteralPath $stage -Destination $runtime
        Move-Item -LiteralPath $partial -Destination $final
    }finally{if(Test-Path -LiteralPath $partial){Remove-Item -LiteralPath $partial -Force -ErrorAction SilentlyContinue}}
    Say 'Runtime ready. Run ElectroGraph-Portable.bat --test before disconnecting.'
    Say 'The runtime directory contains the official engines and Java. No installation or PATH changes.'
    Say 'Keep runtime with this project; downloads is a removable cache, not a runtime dependency.'
    Say ('OFFLINE PACKAGE: '+$final)
    Say 'Copy this ZIP to any compatible Windows x64 computer; no downloads are needed there.' 
} catch {Say ('ERROR '+$_.Exception.Message);Say ('Diagnostics saved: '+$logDir);exit 1} finally {if(Test-Path -LiteralPath $stage){try{Remove-Item -LiteralPath $stage -Recurse -Force}catch{Say ('WARN stage cleanup: '+$_.Exception.Message)}}}
