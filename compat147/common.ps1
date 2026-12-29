$ErrorActionPreference="Stop"
$game=(Resolve-Path -LiteralPath $env:BEAT_SABER_147).Path
$md="$game\Beat Saber_Data\Managed"
Add-Type -Path "$game\Libs\Mono.Cecil.dll"
$res=[Mono.Cecil.DefaultAssemblyResolver]::new()
foreach($d in @($md,"$game\Libs","$game\Plugins")){$res.AddSearchDirectory($d)}
$rp=[Mono.Cecil.ReaderParameters]::new();$rp.AssemblyResolver=$res
function Read-Plugin([string]$name){[Mono.Cecil.ModuleDefinition]::ReadModule("$game\Plugins\$name.dll",$rp)}
