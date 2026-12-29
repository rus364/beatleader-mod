param([Parameter(Mandatory)][string]$InputDll,[Parameter(Mandatory)][string]$OutputDll,
      [string]$Compiler="csc.exe")
. "$PSScriptRoot\common.ps1"
# Input is the local port, including the BeatmapLevel and gameModeName fixes.
if((Get-FileHash -LiteralPath $InputDll).Hash -ne 'E53227D1B606ACDB62BBA8CBAE4DB7FA1505B009AC48BC53547569CC555B7E26'){throw 'Unknown BeatLeader port'}
if(Test-Path -LiteralPath $OutputDll){throw 'Use a new staging file'}
$temp=Join-Path ([IO.Path]::GetTempPath()) ("Visor-"+[Guid]::NewGuid()+".dll")
try {
    $refs='mscorlib','netstandard','System','System.Core','UnityEngine.CoreModule' | ForEach-Object {"/reference:$md\$_.dll"}
    & $Compiler /nologo /noconfig /nostdlib+ /target:library /langversion:7.3 /optimize+ /deterministic "/out:$temp" $refs "$PSScriptRoot\ReplayVisor.cs"
    if($LASTEXITCODE){throw 'Visor compile error'}
    $src=[Mono.Cecil.ModuleDefinition]::ReadModule($temp,$rp)
    $visor=$src.GetType('BeatLeader.Replayer.Emulation.ReplayVisor')
    if(!$visor -or $visor.HasNestedTypes){throw 'Unexpected visor class'}
    foreach($method in $visor.Methods){$null=$method.Body.Instructions.Count}
} finally {if(!$src -and (Test-Path -LiteralPath $temp)){Remove-Item -LiteralPath $temp}}
$a=[Mono.Cecil.ModuleDefinition]::ReadModule($InputDll,$rp)
try {
    # Keep this single, self-contained component in BeatLeader (no second plugin).
    [void]$src.Types.Remove($visor)
    $a.Types.Add($visor)
    $visor.BaseType=$a.ImportReference($visor.BaseType)
    foreach($field in $visor.Fields){$field.FieldType=$a.ImportReference($field.FieldType)}
    foreach($method in $visor.Methods){
        $method.ReturnType=$a.ImportReference($method.ReturnType)
        foreach($p in $method.Parameters){$p.ParameterType=$a.ImportReference($p.ParameterType)}
        foreach($v in $method.Body.Variables){$v.VariableType=$a.ImportReference($v.VariableType)}
        foreach($ins in $method.Body.Instructions){
            $r=$ins.Operand
            if($r -is [Mono.Cecil.MemberReference] -and $r.Module -ne $a){$ins.Operand=$a.ImportReference($r)}
        }
    }
    $body=$a.GetType('BeatLeader.Replayer.Emulation.VirtualPlayerAvatarBody')
    $settings=$body.Methods | Where-Object Name -eq ApplySettings
    $call=$settings.Body.Instructions[5]
    if($call.Operand.Name -ne 'SetActive' -or $call.Previous.Operand.Name -ne 'get_HeadEnabled'){throw 'Unexpected head toggle'}
    $il=$settings.Body.GetILProcessor()
    $il.InsertBefore($call,$il.Create([Mono.Cecil.Cil.OpCodes]::Ldarg_1))
    $il.InsertBefore($call,$il.Create([Mono.Cecil.Cil.OpCodes]::Isinst,$a.GetType('BeatLeader.Models.BattleRoyaleBodySettings')))
    $call.OpCode=[Mono.Cecil.Cil.OpCodes]::Call
    $call.Operand=($visor.Methods | Where-Object Name -eq Show)
    $offsets=($a.GetTypeReferences() | Where-Object FullName -eq VRControllersValueSettingsOffsets).Resolve()
    if(($offsets.Fields.FullName -join ',') -ne 'BeatSaber.GameSettings.ControllerProfilesModel VRControllersValueSettingsOffsets::_controllersProfile'){throw 'Unexpected VR offsets'}
    $awake=$a.GetType('BeatLeader.Replayer.MenuControllersManager').Methods | Where-Object Name -eq Awake
    $il=$awake.Body.GetILProcessor()
    # Only remove the two obsolete writes. The controller profile and Zenject injection are required.
    $writes=@($awake.Body.Instructions | Where-Object { $_.Operand -is [Mono.Cecil.MethodReference] -and $_.Operand.FullName -like '*::SetField<VRControllersValueSettingsOffsets,SettingsManager>*' })
    if($writes.Count -ne 2){throw 'Expected left and right writes'}
    foreach($call in $writes){
        $i=$awake.Body.Instructions.IndexOf($call)
        $block=$awake.Body.Instructions[($i-7)..$i]
        if(($block.OpCode.Name -join ',') -ne 'ldarg.0,call,ldfld,castclass,ldstr,ldarg.0,ldfld,call' -or $block[4].Operand -ne '_settingsManager'){throw 'Unexpected assignment'}
        foreach($op in $block){$il.Remove($op)}
    }
    # The original listener lives under the camera disabled by GarbageDisablerTweak.
    # Attach a replacement only when no listener is present in the active hierarchy.
    $core=$a.GetType('BeatLeader.Replayer.ReplayerExtraObjectsProvider')
    $start=$core.Methods | Where-Object Name -eq Start
    $il=$start.Body.GetILProcessor()
    $end=$start.Body.Instructions[-1]
    if($end.OpCode.Name -ne 'ret' -or $end.Previous.Operand.Name -ne 'ApplyOffsets'){throw 'Unexpected replay Start'}
    $go=($a.GetTypeReferences() | Where-Object FullName -eq UnityEngine.GameObject).Resolve()
    $audio=($a.GetTypeReferences() | Where-Object FullName -eq UnityEngine.AudioSource).Resolve().Module
    $listener=$a.ImportReference($audio.GetType('UnityEngine.AudioListener'))
    $find=$go.BaseType.Resolve().Methods | Where-Object {$_.Name -eq 'FindAnyObjectByType' -and $_.HasGenericParameters -and !$_.HasParameters}
    $add=$go.Methods | Where-Object {$_.Name -eq 'AddComponent' -and $_.HasGenericParameters -and !$_.HasParameters}
    $lookup=[Mono.Cecil.GenericInstanceMethod]::new($a.ImportReference($find))
    $attach=[Mono.Cecil.GenericInstanceMethod]::new($a.ImportReference($add))
    $lookup.GenericArguments.Add($listener)
    $attach.GenericArguments.Add($listener)
    $component=($a.GetTypeReferences() | Where-Object FullName -eq UnityEngine.Component).Resolve()
    $getObject=$component.Methods | Where-Object Name -eq get_gameObject
    $child=$component.Methods | Where-Object {$_.Name -eq 'GetComponentInChildren' -and $_.HasGenericParameters -and !$_.HasParameters}
    $getCamera=[Mono.Cecil.GenericInstanceMethod]::new($a.ImportReference($child))
    $getCamera.GenericArguments.Add(($a.GetTypeReferences() | Where-Object FullName -eq UnityEngine.Camera))
    # Use the tracked replay camera. Camera2 can suppress that camera in FPFC,
    # in which case the listener belongs to the replay root for the same lifetime.
    $target=$il.Create([Mono.Cecil.Cil.OpCodes]::Callvirt,$a.ImportReference($getObject))
    $il.InsertBefore($end,$il.Create([Mono.Cecil.Cil.OpCodes]::Call,$lookup))
    $il.InsertBefore($end,$il.Create([Mono.Cecil.Cil.OpCodes]::Brtrue,$end))
    $il.InsertBefore($end,$il.Create([Mono.Cecil.Cil.OpCodes]::Ldarg_0))
    $il.InsertBefore($end,$il.Create([Mono.Cecil.Cil.OpCodes]::Call,$getCamera))
    $il.InsertBefore($end,$il.Create([Mono.Cecil.Cil.OpCodes]::Dup))
    $il.InsertBefore($end,$il.Create([Mono.Cecil.Cil.OpCodes]::Brtrue,$target))
    $il.InsertBefore($end,$il.Create([Mono.Cecil.Cil.OpCodes]::Pop))
    $il.InsertBefore($end,$il.Create([Mono.Cecil.Cil.OpCodes]::Ldarg_0))
    $il.InsertBefore($end,$target)
    $il.InsertBefore($end,$il.Create([Mono.Cecil.Cil.OpCodes]::Callvirt,$attach))
    $il.InsertBefore($end,$il.Create([Mono.Cecil.Cil.OpCodes]::Pop))
    # The full reset ring used to remain visible until the left controller reported input.
    $panel=$a.GetType('BeatLeader.UI.Replayer.ReplayerFloatingPanelResetController')
    $init=$panel.Methods | Where-Object Name -eq OnInitialize
    $il=$init.Body.GetILProcessor()
    $ret=$init.Body.Instructions[-1]
    $il.InsertBefore($ret,$il.Create([Mono.Cecil.Cil.OpCodes]::Ldarg_0))
    $il.InsertBefore($ret,$il.Create([Mono.Cecil.Cil.OpCodes]::Call,($panel.Methods | Where-Object Name -eq RefreshAnimation)))
    # Watch goes through Heck before starting playback. Keep the beatmap
    # characteristic in BeatmapKey. The game mode for a single replay is Solo.
    $heck=[Mono.Cecil.ModuleDefinition]::ReadModule((Join-Path $game 'Plugins/Heck.dll'),$rp)
    try {
        $ctors=@($heck.GetType('Heck.PlayView.StartStandardLevelParameters').Methods | Where-Object {
            $_.Name -eq '.ctor' -and $_.IsPublic -and $_.Parameters.Count -gt 1
        })
        $signature='GameMode,BeatmapKey&,BeatmapLevel,OverrideEnvironmentSettings,ColorScheme,System.Boolean,GameplayModifiers,PlayerSpecificSettings,PracticeSettings,EnvironmentsListModel,GameplayAdditionalInformation,System.Action,System.Action`1<Zenject.DiContainer>,System.Action`2<StandardLevelScenesTransitionSetupData,LevelCompletionResults>,System.Action`2<LevelScenesTransitionSetupData,LevelCompletionResults>,IBeatmapLevelData'
        if($ctors.Count -ne 1 -or ($ctors[0].Parameters.ParameterType.FullName -join ',') -ne $signature){throw 'Unexpected Heck play parameters'}
    } finally {$heck.Dispose()}
    $mode=$a.GetTypeReferences() | Where-Object FullName -eq GameMode
    $solo=$mode.Resolve().Fields | Where-Object Name -eq Solo
    if($solo.Constant -ne 0){throw 'Unexpected GameMode.Solo'}
    $create=$a.GetType('BeatLeader.Interop.HeckInterop').Methods | Where-Object Name -eq CreateStartData
    $il=$create.Body.GetILProcessor()
    $array=$create.Body.Instructions | Where-Object {$_.OpCode.Name -eq 'newarr' -and $_.Operand.FullName -eq 'System.Object'}
    $first=$array.Next.Next.Next
    if($array.Previous.Operand -ne 17 -or $first.Previous.OpCode.Name -ne 'ldc.i4.0' -or $first.OpCode.Name -ne 'ldarg.0' -or $first.Next.OpCode.Name -ne 'stelem.ref'){throw 'Unexpected Heck argument array'}
    $array.Previous.Operand=[sbyte]16
    $first.OpCode=[Mono.Cecil.Cil.OpCodes]::Ldc_I4_0
    $il.InsertAfter($first,$il.Create([Mono.Cecil.Cil.OpCodes]::Box,$mode))
    $a.Mvid=[Guid]'b2d1db59-e751-45cd-b7d8-279c61e24efe'
    $a.Write($OutputDll)
} finally {$a.Dispose();$src.Dispose();Remove-Item -LiteralPath $temp}
$check=[Mono.Cecil.ModuleDefinition]::ReadModule($OutputDll,$rp)
try {
    $ops=($check.GetType('BeatLeader.Replayer.MenuControllersManager').Methods | Where-Object Name -eq Awake).Body.Instructions
    if(@($ops | Where-Object { $_.Operand -eq '_settingsManager' }).Count -or
       @($ops | Where-Object { $_.Operand -eq '_controllersProfile' }).Count -ne 2 -or
       @($ops | Where-Object { $_.Operand.Name -eq 'InjectComponentsInChildren' }).Count -ne 2 -or
       @($ops | Where-Object { $_.Operand.Name -eq 'SetInputControllers' }).Count -ne 1){throw 'Invalid replay controller setup'}
    $start=($check.GetType('BeatLeader.Replayer.ReplayerExtraObjectsProvider').Methods | Where-Object Name -eq Start)
    $calls=$start.Body.Instructions.Operand | Where-Object {$_ -is [Mono.Cecil.MethodReference]}
    foreach($call in $calls){if(!$call.Resolve()){throw $call.FullName}}
    if(@($calls | Where-Object {$_.FullName -like '*<UnityEngine.AudioListener>()'}).Count -ne 2){throw 'Invalid listener setup'}
    if($check.AssemblyReferences.Name -like 'Visor-*' -or !$check.GetType($visor.FullName)){throw 'Visor not embedded'}
    $create=$check.GetType('BeatLeader.Interop.HeckInterop').Methods | Where-Object Name -eq CreateStartData
    $array=$create.Body.Instructions | Where-Object {$_.OpCode.Name -eq 'newarr'}
    if($array.Previous.Operand -ne 16 -or $array.Next.Next.Next.OpCode.Name -ne 'ldc.i4.0' -or $array.Next.Next.Next.Next.Operand.FullName -ne 'GameMode'){throw 'Invalid Watch setup'}
    'Verified Watch, replay controller, listener and visor setup'
} finally {$check.Dispose()}
