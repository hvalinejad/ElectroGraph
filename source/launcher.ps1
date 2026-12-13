param([string]$Encoded)
$ErrorActionPreference = 'Stop'
$utf8 = [System.Text.UTF8Encoding]::new($false)
[Console]::InputEncoding = $utf8
[Console]::OutputEncoding = $utf8
$OutputEncoding = $utf8
$listener = $null
# Shared mutable state: the BAT invokes a dynamic ScriptBlock in a child scope.
# Do not mix local variables with $script: assignments (which target a different scope).
$neoState = @{Process=$null; ErrorTask=$null; RunDir=$null; Ready=$false}
$packageRoot = Split-Path -Parent $env:EG_LAUNCHER
$runtime = Join-Path $packageRoot "runtime"
$javaExe = Join-Path $runtime "jdk\bin\java.exe"
$neoCP = (Join-Path $runtime "classes-neo") + ";" + (Join-Path $runtime "neo4j\lib\*")
$gephiCP = (Join-Path $runtime "classes-gephi") + ";" + (Join-Path $runtime "gephi\gephi-toolkit.jar")
$logState = @{File=$null}
function Log([string]$level, [string]$message) {
    $message = $message -replace '[\x00-\x1f\x7f]', ' '
    $line = '[{0}] [{1}] {2}' -f (Get-Date -Format 'yyyy-MM-dd HH:mm:ss.fff'), $level, $message
    Write-Host $line
    if ($logState.File) {
        try { [IO.File]::AppendAllText($logState.File, $line + [Environment]::NewLine, $utf8) }
        catch { Write-Host ('[WARN] Cannot write log file: ' + $_.Exception.Message); $logState.File = $null }
    }
}
function Reply($stream, [int]$status, [string]$contentType, [byte[]]$body) {
    $reason = switch ($status) { 200 {'OK'} 204 {'No Content'} 503 {'Service Unavailable'} 400 {'Bad Request'} 403 {'Forbidden'} 404 {'Not Found'} 405 {'Method Not Allowed'} 413 {'Payload Too Large'} default {'Internal Server Error'} }
    $header = "HTTP/1.1 $status $reason`r`nContent-Type: $contentType`r`nContent-Length: $($body.Length)`r`nConnection: close`r`nCache-Control: no-store`r`nX-Content-Type-Options: nosniff`r`nReferrer-Policy: no-referrer`r`nX-Frame-Options: DENY`r`nContent-Security-Policy: default-src 'self'; script-src 'self' 'unsafe-inline'; style-src 'self' 'unsafe-inline'; img-src 'self' data:; connect-src 'self'; object-src 'none'; base-uri 'none'; frame-ancestors 'none'`r`n`r`n"
    $hb = [Text.Encoding]::ASCII.GetBytes($header)
    $stream.Write($hb,0,$hb.Length)
    if ($body.Length -gt 0) { $stream.Write($body,0,$body.Length) }
    $stream.Flush()
}
function TextReply($stream,[int]$status,[string]$message) { Reply $stream $status 'text/plain; charset=utf-8' ($utf8.GetBytes($message)) }
function ReadRequest($stream) {
    $mem = New-Object IO.MemoryStream
    $buffer = New-Object byte[] 4096
    $end = -1
    try {
        while ($end -lt 0) {
            $n = $stream.Read($buffer,0,$buffer.Length)
            if ($n -eq 0) { return $null }
            $mem.Write($buffer,0,$n)
            $ascii = [Text.Encoding]::ASCII.GetString($mem.GetBuffer(),0,[int]$mem.Length)
            $end = $ascii.IndexOf("`r`n`r`n",[StringComparison]::Ordinal)
            if (($end -lt 0 -and $mem.Length -gt 32768) -or $end -gt 32768) { throw 'Headers too large' }
        }
        $lines = $ascii.Substring(0,$end) -split "`r`n"
        $first = $lines[0] -split ' '
        if ($first.Count -ne 3 -or $first[2] -notmatch '^HTTP/1\.[01]$') { throw 'Invalid request line' }
        $headers = @{}
        for ($i=1;$i -lt $lines.Count;$i++) { $idx=$lines[$i].IndexOf(':'); if ($idx -lt 1) { throw 'Invalid header' }; $key=$lines[$i].Substring(0,$idx).Trim(); if ($headers.ContainsKey($key) -and $key -in @('Host','Content-Length','Origin','Transfer-Encoding')) { throw 'Duplicate header' }; $headers[$key]=$lines[$i].Substring($idx+1).Trim() }
        if ($headers.ContainsKey('Transfer-Encoding')) { throw 'Transfer encoding not supported' }
        $len = 0
        if ($headers.ContainsKey('Content-Length')) { if (-not [int]::TryParse($headers['Content-Length'],[ref]$len) -or $len -lt 0 -or $len -gt 131072) { throw 'Invalid or excessive content length' } }
        $offset = $end+4
        while ($mem.Length -lt ($offset+$len)) { $n=$stream.Read($buffer,0,[Math]::Min($buffer.Length,[int]($offset+$len-$mem.Length))); if ($n -le 0) { throw 'Incomplete body' }; $mem.Write($buffer,0,$n) }
        return @{Method=$first[0]; Path=$first[1]; Headers=$headers; Body=$utf8.GetString($mem.GetBuffer(),$offset,$len)}
    } finally { $mem.Dispose() }
}
function ReadNeo([int]$seconds=120) {
    $deadline=[DateTime]::UtcNow.AddSeconds($seconds)
    while([DateTime]::UtcNow -lt $deadline) {
        $task=$neoState.Process.StandardOutput.ReadLineAsync()
        $ms=[Math]::Max(1,[int]($deadline-[DateTime]::UtcNow).TotalMilliseconds)
        if(-not $task.Wait($ms)){throw 'Neo4j response timed out'}
        $line=$task.Result
        if($null -eq $line){
            $code=if($neoState.Process.HasExited){$neoState.Process.ExitCode}else{'unknown'}
            throw ('Neo4j process stopped; exit code: '+$code)
        }
        if($line.StartsWith('EG:')){return (ConvertFrom-Json -InputObject $line.Substring(3))}
        Log NEO4J $line
    }
    throw 'Neo4j response timed out'
}
function SendNeo([string]$message) {
    # Windows PowerShell 5.1 / .NET Framework: avoid a UTF-8 BOM in the JSON pipe.
    $bytes=$utf8.GetBytes($message+"`n")
    $pipe=$neoState.Process.StandardInput.BaseStream
    $pipe.Write($bytes,0,$bytes.Length)
    $pipe.Flush()
}
function StartNeo {
    $neoState.RunDir=Join-Path ([IO.Path]::GetTempPath()) ('ElectroGraph-DB-'+[Guid]::NewGuid().ToString('N'))
    [IO.Directory]::CreateDirectory($neoState.RunDir)|Out-Null
    $psi=New-Object Diagnostics.ProcessStartInfo
    $psi.FileName=$javaExe
    $dataPath=Join-Path $packageRoot 'source\data\graph.json'
    $psi.Arguments='-Xms128m -Xmx768m -Dfile.encoding=UTF-8 --add-opens=java.base/java.nio=ALL-UNNAMED --add-opens=java.base/java.io=ALL-UNNAMED --add-opens=java.base/sun.nio.ch=ALL-UNNAMED --add-opens=java.base/java.lang=ALL-UNNAMED -cp "'+$neoCP+'" NeoBridge "'+$dataPath+'" "'+$neoState.RunDir+'"'
    $psi.UseShellExecute=$false;$psi.CreateNoWindow=$true;$psi.RedirectStandardInput=$true;$psi.RedirectStandardOutput=$true;$psi.RedirectStandardError=$true
    $psi.StandardOutputEncoding=$utf8;$psi.StandardErrorEncoding=$utf8
    
    $neoState.Process=[Diagnostics.Process]::Start($psi)
    $neoState.ErrorTask=$neoState.Process.StandardError.ReadToEndAsync()
    Log NEO4J ('Java bridge process started; PID '+$neoState.Process.Id)
    $r=ReadNeo 120
    if(-not $r.ok -or $r.mode -ne 'neo4j' -or $r.nodes -ne 165 -or $r.edges -ne 289){throw ('Neo4j seed verification failed: '+(ConvertTo-Json -InputObject $r -Compress))}
    $neoState.Ready=$true
    # Verify the LIVE stdin/stdout channel, not only the Java startup message.
    $health=NeoQuery @{op='health'}
    if($health.mode -ne 'neo4j' -or $health.status -ne 'ok'){throw 'Neo4j live health verification failed'}
    Log NEO4J 'Live health -> OK'
    $graph=NeoQuery @{op='graph'}
    if(@($graph.nodes).Count -ne 165 -or @($graph.edges).Count -ne 289 -or @($graph.categories).Count -ne 12){throw 'Neo4j live graph verification failed'}
    Log NEO4J 'Live graph -> OK (165 formulas / 289 relationships / 12 categories)'
    $path=NeoQuery @{op='path';start='ohm';end='buck';kind='all';directed=$false}
    if(@($path.edges).Count -ne 3 -or @($path.nodes).Count -ne 4 -or $path.nodes[0] -ne 'ohm' -or $path.nodes[-1] -ne 'buck'){throw 'Neo4j live shortestPath verification failed'}
    Log NEO4J 'Live Cypher shortestPath -> OK (3 hops)'
    Log NEO4J ('Embedded engine ready: '+$r.nodes+' formulas / '+$r.edges+' relationships')
}
function StopNeo {
    if($neoState.Process){
        try {if(-not $neoState.Process.HasExited){SendNeo '{"op":"quit"}';$neoState.Process.StandardInput.Close();if(-not $neoState.Process.WaitForExit(15000)){$neoState.Process.Kill();$neoState.Process.WaitForExit()}}}catch{try{$neoState.Process.Kill()}catch{}}
        try{if($neoState.ErrorTask -and $neoState.ErrorTask.IsCompleted){foreach($line in ($neoState.ErrorTask.Result -split "`r?`n")){if($line.Trim()){Log NEO4J $line}}}}catch{}
        $neoState.Process.Dispose();$neoState.Process=$null; $neoState.ErrorTask=$null
    }
    $neoState.Ready=$false
    if($neoState.RunDir -and (Test-Path -LiteralPath $neoState.RunDir)){try{Remove-Item -LiteralPath $neoState.RunDir -Recurse -Force}catch{Log WARN ('Database cleanup: '+$_.Exception.Message)}}
}
function NeoQuery($request) {
    if(-not $neoState.Ready -or -not $neoState.Process -or $neoState.Process.HasExited){throw 'Bundled Neo4j is not running'}
    try{SendNeo (ConvertTo-Json -InputObject $request -Compress);$r=ReadNeo 60}catch{$neoState.Ready=$false;throw}
    if(-not $r.ok){throw ('Neo4j '+$request.op+': '+[string]$r.error)};return $r.data
}
function PathArgs([string]$path){
    $parts=@{};foreach($p in (($path -split '\?',2)[1] -split '&')){$kv=$p -split '=',2;if($kv.Count -ne 2){throw 'Invalid query'};$key=[Uri]::UnescapeDataString($kv[0]);$value=[Uri]::UnescapeDataString($kv[1]);if($parts.ContainsKey($key)){throw 'Duplicate query parameter'};$parts[$key]=$value}
    if($parts.start -notmatch '^[a-zA-Z0-9_-]{1,100}$' -or $parts.end -notmatch '^[a-zA-Z0-9_-]{1,100}$' -or $parts.kind -notmatch '^(all|CONCEPT|DERIVATION|HISTORICAL)$' -or $parts.directed -notmatch '^(true|false)$'){throw 'Invalid path arguments'}
    return @{op='path';start=$parts.start;end=$parts.end;kind=$parts.kind;directed=($parts.directed -eq 'true')}
}
try {
    Write-Host '============================================================'
    Write-Host ' ElectroGraph 2.8 Portable | Windows local mode'
    Write-Host ' Embedded Neo4j / Gephi Toolkit / offline dashboard'
    Write-Host '============================================================'
    try {
        $logDir = Join-Path $env:LOCALAPPDATA 'ElectroGraph\logs'
        [IO.Directory]::CreateDirectory($logDir) | Out-Null
        $logState.File = Join-Path $logDir ('ElectroGraph-' + (Get-Date -Format 'yyyyMMdd-HHmmss') + '-' + $PID + '.log')
    } catch { Write-Host ('[WARN] Disk logging unavailable: ' + $_.Exception.Message) }
    Log INFO 'Launcher started. All runtime paths are relative to the package.'
    Log INFO 'LIVE-SCOPE-FIX active (shared Neo4j process state).'
    Log INFO ('Package root: ' + $packageRoot)
    if ((Test-Path -LiteralPath $javaExe) -and (Test-Path -LiteralPath (Join-Path $runtime 'classes-neo\NeoBridge.class')) -and (Test-Path -LiteralPath (Join-Path $runtime 'neo4j\lib'))) {
        try { StartNeo } catch { Log ERROR ('Neo4j startup/live verification: '+$_.Exception.Message); Log ERROR $_.ScriptStackTrace; StopNeo }
    } else { Log WARN 'Official runtime is not bundled yet. Run Prepare-Offline-Package.bat once on an internet-connected PC. Preview only until then.' }
    if ($logState.File) { Log INFO ('Log file: ' + $logState.File) }
    Log INFO 'Reading embedded application and graph dataset...'
    $compressed = [Convert]::FromBase64String($Encoded)
    $memInput = [IO.MemoryStream]::new([byte[]]$compressed)
    $gzip = [IO.Compression.GZipStream]::new($memInput,[IO.Compression.CompressionMode]::Decompress)
    $reader = [IO.StreamReader]::new($gzip,$utf8)
    try { $html = $reader.ReadToEnd() } finally { $reader.Dispose(); $memInput.Dispose() }
    if (-not $html.Contains('__EG_SESSION_TOKEN__')) { throw 'Embedded HTML is invalid.' }
    $token = [Guid]::NewGuid().ToString('N') + [Guid]::NewGuid().ToString('N')
    $ready=if($neoState.Ready){'true'}else{'false'}
    $fontDir=Join-Path $runtime 'fonts'
    $fontCss=''
    if((Test-Path -LiteralPath (Join-Path $fontDir 'Vazirmatn-Regular.woff2')) -and (Test-Path -LiteralPath (Join-Path $fontDir 'Vazirmatn-Bold.woff2'))){
        $fontCss='<style>@font-face{font-family:Vazir;src:url(/fonts/Vazirmatn-Regular.woff2) format("woff2");font-weight:400;font-display:swap}@font-face{font-family:Vazir;src:url(/fonts/Vazirmatn-Bold.woff2) format("woff2");font-weight:700;font-display:swap}</style>'
        Log INFO 'Bundled Persian font ready.'
    }
    $htmlBytes = $utf8.GetBytes($html.Replace('__EG_SESSION_TOKEN__',$token).Replace('__EG_OFFICIAL_READY__',$ready).Replace('</head>',$fontCss+'</head>'))
    Log INFO 'Embedded graph and LaTeX SVG loaded. Runtime never downloads.'
    $port = 0
    foreach ($candidate in 8765..8785) {
        $candidateListener = [Net.Sockets.TcpListener]::new([Net.IPAddress]::Loopback,[int]$candidate)
        try { $candidateListener.Start(); $listener=$candidateListener; $port=$candidate; break }
        catch { $candidateListener.Stop(); Log WARN ('Port ' + $candidate + ' unavailable; trying next port.') }
    }
    if (-not $listener) { throw 'No available local port in range 8765-8785.' }
    $hostName = '127.0.0.1:' + $port
    $origin = 'http://' + $hostName
    Log INFO ('Local server listening: ' + $origin + '/')
    Log INFO ('Neo4j live availability: ' + $neoState.Ready)
    Log INFO 'Only loopback connections are accepted. Keep this CMD window open.'
    try { $launchUrl=$origin + '/'; if ($env:EG_RUN_TEST -eq '1') { $launchUrl += '#selftest'; Log INFO 'Offline self-test requested.' }; Start-Process $launchUrl; Log INFO ('Default browser launch requested: ' + $launchUrl) }
    catch { Log WARN ('Browser launch failed; open this address manually: ' + $origin + '/') }
    Log INFO 'Press Ctrl+C or close this window to stop. No service is installed.'
    while ($true) {
        if (-not $listener.Pending()) { Start-Sleep -Milliseconds 35; continue }
        $client = $listener.AcceptTcpClient()
        $stream = $null
        try {
            $client.ReceiveTimeout = 1800; $client.SendTimeout = 3000
            $stream = $client.GetStream()
            $req = ReadRequest $stream
            if ($null -eq $req) { continue }
            if ($req.Headers['Host'] -ne $hostName) { TextReply $stream 403 'Forbidden host'; Log WARN 'Rejected non-local Host header.'; continue }
            if ($req.Method -eq 'GET' -and ($req.Path -eq '/' -or $req.Path -eq '/index.html')) {
                Reply $stream 200 'text/html; charset=utf-8' $htmlBytes; Log HTTP 'GET / -> 200'; continue
            }
            if ($req.Method -eq 'GET' -and $req.Path -in @('/fonts/Vazirmatn-Regular.woff2','/fonts/Vazirmatn-Bold.woff2')) {
                $font=Join-Path $fontDir ([IO.Path]::GetFileName($req.Path))
                if(Test-Path -LiteralPath $font){Reply $stream 200 'font/woff2' ([IO.File]::ReadAllBytes($font));Log HTTP ($req.Path+' -> 200')}else{TextReply $stream 404 'Font unavailable'}
                continue
            }
            if ($req.Method -eq 'GET' -and $req.Path -eq '/favicon.ico') { Reply $stream 204 'image/x-icon' ([byte[]]@()); continue }
            if ($req.Method -eq 'GET' -and $req.Path -eq '/health') { Reply $stream 200 'application/json; charset=utf-8' ($utf8.GetBytes('{"status":"ok","mode":"portable"}')); Log HTTP 'GET /health -> 200'; continue }
            # Real embedded Neo4j queries through the private process, no external service.
            if ($req.Method -eq 'GET' -and ($req.Path -eq '/api/health' -or $req.Path -eq '/api/graph' -or $req.Path -match '^/api/path\?[a-zA-Z0-9_=&%+\-\.]{1,2048}$')) {
                try {
                    $request=if($req.Path -eq '/api/health'){@{op='health'}}elseif($req.Path -eq '/api/graph'){@{op='graph'}}else{PathArgs $req.Path}
                    $result=NeoQuery $request
                    $json=ConvertTo-Json -InputObject $result -Depth 20 -Compress
                    Reply $stream 200 'application/json; charset=utf-8' ($utf8.GetBytes($json));Log NEO4J ('Cypher '+$request.op+' -> 200')
                }catch{Log ERROR ('Neo4j '+$req.Path+': '+$_.Exception.Message);TextReply $stream 503 'Neo4j unavailable; see CMD log'}
                continue
            }
            if ($req.Method -eq 'GET' -and $req.Path -eq '/gephi-layout') {
                if ($req.Headers['X-EG-Token'] -cne $token) { TextReply $stream 403 'Invalid session'; continue }
                $gdir = Join-Path (Split-Path -Parent $env:EG_LAUNCHER) 'source\gephi'
                $jar = Join-Path $runtime 'gephi\gephi-toolkit.jar'; $class = Join-Path $runtime 'classes-gephi\GephiBridge.class'; $inputFile = Join-Path $gdir 'graph.gexf'
                if (-not (Test-Path -LiteralPath $javaExe) -or -not (Test-Path -LiteralPath $jar) -or -not (Test-Path -LiteralPath $class) -or -not (Test-Path -LiteralPath $inputFile)) {
                    TextReply $stream 503 'Bundled Gephi Toolkit unavailable'; Log WARN 'Gephi Toolkit runtime missing. Run preparation on a connected PC.'; continue
                }
                $proc = $null
                $result = Join-Path ([IO.Path]::GetTempPath()) ('ElectroGraph-' + [Guid]::NewGuid().ToString('N') + '.gexf')
                try {
                    Log GEPHI 'Running real Gephi Toolkit ForceAtlas2 (maximum 300 passes).'
                    # Start a bounded subprocess; stdout/stderr are written to the same CMD and log.
                    $psi = New-Object Diagnostics.ProcessStartInfo
                    $psi.FileName=$javaExe; $psi.Arguments='-Xmx768m -Dfile.encoding=UTF-8 -Djava.awt.headless=true --add-opens=java.base/java.net=ALL-UNNAMED -cp "'+$gephiCP+'" GephiBridge "'+$inputFile+'" "'+$result+'"'
                    $psi.UseShellExecute=$false; $psi.CreateNoWindow=$true; $psi.RedirectStandardOutput=$true; $psi.RedirectStandardError=$true
                    $proc=[Diagnostics.Process]::Start($psi); $stdout=$proc.StandardOutput.ReadToEndAsync(); $stderr=$proc.StandardError.ReadToEndAsync()
                    if (-not $proc.WaitForExit(120000)) { $proc.Kill(); $proc.WaitForExit(); throw 'Gephi timed out' }
                    foreach($line in (($stdout.Result + "`n" + $stderr.Result) -split "`r?`n")) { if($line.Trim()){Log GEPHI $line} }
                    if ($proc.ExitCode -ne 0 -or -not (Test-Path -LiteralPath $result)) { throw 'Gephi failed to export GEXF' }
                    $bytes=[IO.File]::ReadAllBytes($result); if($bytes.Length -gt 5000000){throw 'GEXF output too large'}
                    Reply $stream 200 'application/xml; charset=utf-8' $bytes; Log GEPHI 'GEXF result delivered to browser.'
                } catch { TextReply $stream 503 'Gephi Toolkit failed'; Log ERROR ('Gephi: ' + $_.Exception.Message) }
                finally { if(Test-Path -LiteralPath $result){Remove-Item -LiteralPath $result -Force}; if($proc){$proc.Dispose()} }
                continue
            }
            if ($req.Method -eq 'POST' -and $req.Path -eq '/events') {
                if ($req.Headers['Origin'] -ne $origin) { TextReply $stream 403 'Forbidden origin'; Log WARN 'Rejected cross-origin event request.'; continue }
                try { $packet = ConvertFrom-Json -InputObject $req.Body -ErrorAction Stop } catch { TextReply $stream 400 'Invalid JSON'; continue }
                if ($packet.token -cne $token) { TextReply $stream 403 'Invalid session'; Log WARN 'Rejected invalid logging session.'; continue }
                $events = @($packet.events)
                if ($events.Count -gt 30) { TextReply $stream 413 'Too many events'; continue }
                foreach ($ev in $events) {
                    if ($null -eq $ev -or $ev.event -cnotmatch '^[A-Z_]{1,48}$') { continue }
                    $detail = ConvertTo-Json -InputObject $ev.detail -Depth 8 -Compress
                    if ($detail.Length -gt 5000) { $detail = $detail.Substring(0,5000) + ' [truncated]' }
                    Log ([string]$ev.event) $detail
                }
                Reply $stream 204 'text/plain' ([byte[]]@()); continue
            }
            TextReply $stream 404 'Not found'; Log HTTP ($req.Method + ' ' + $req.Path + ' -> 404')
        } catch {
            # Browsers may open speculative sockets or close them without sending a request.
            if ($_.Exception.Message -notmatch 'timed out|forcibly closed|Unable to read data|Unable to write data') { Log WARN ('Request failed: ' + $_.Exception.Message) }
            if ($stream) { try { TextReply $stream 400 'Bad request' } catch {} }
        } finally { if ($stream) {$stream.Dispose()}; $client.Close() }
    }
} catch { Log ERROR $_.Exception.Message; exit 1 }
finally { if ($listener) { $listener.Stop() }; StopNeo; Log INFO 'Local server stopped.' }
