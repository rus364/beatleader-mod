# BeatLeader for Steam 1.47.0 (38915)

Unofficial compatibility branch. This release contains a binary difference only. BSManager rus364 verifies the original archive, the patch and the resulting DLL. No game files are included. The source branch records the port. The binary base is the pinned upstream package, which can differ from the default branch.

* Original archive https://github.com/BeatLeader/beatleader-mod/releases/download/v0.10.666/BeatLeader-0.10.666-1.45.zip
* Input DLL SHA-256 a3a8a74e39668776ec0705356a21739e27a18f1582519efe5463d260642543f9
* Output DLL SHA-256 a7b15fdb74b1d7b225e3c51a56fbf54fd34ba7f61f3b3388a6be45216236ef26
* Patch SHA-256 cff86bced0945b90e986d9e20378a7c90ea917ebdae8a242fbdd6ec896d64d37

Watch in Replay Manager now passes GameMode.Solo and the 16 arguments expected by Heck 1.8.4. The build script verifies the installed Heck constructor. The desktop check opened a saved replay through the Watch handler, paused, resumed and returned to the menu.

Replay changes are also shown in Source. For the tested incremental build, start with the previous rus364 r1 port (SHA-256 e53227d1b606acdb62bba8cbae4db7fa1505b009ac48bc53547569cc555b7e26). Set BEAT_SABER_147 to the game directory. From compat147 run Replay147.ps1 with -Compiler pointing to Roslyn csc.exe, -InputDll pointing to r1 and -OutputDll pointing to a new staging file. The full release correction applies directly to the original upstream DLL, without an r1 install. In the standard replay, Head toggles the translucent headset. The replay panel, sound and exit were tested on desktop with simulated VR UI. Headset verification is pending.
