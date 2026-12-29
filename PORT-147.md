# BeatLeader for Steam 1.47.0 (38915)

Unofficial compatibility branch. This release contains a binary difference only. BSManager rus364 verifies the original archive, the patch and the resulting DLL. No game files are included. The source branch records the port. The binary base is the pinned upstream package, which can differ from the default branch.

* Original archive https://github.com/BeatLeader/beatleader-mod/releases/download/v0.10.666/BeatLeader-0.10.666-1.45.zip
* Input DLL SHA-256 a3a8a74e39668776ec0705356a21739e27a18f1582519efe5463d260642543f9
* Output DLL SHA-256 2e9e58c1a03d120ce119ad2b6fe9ab28dd2726d5ff354a55c9e56b48c2f7dcd0
* Patch SHA-256 d325d64e09a71c5e2c47e2e8b640d6345a019ccd7e8a7a1fca29d44621a6d489

Replay changes are also shown in Source. For the tested incremental build, start with the previous rus364 r1 port (SHA-256 e53227d1b606acdb62bba8cbae4db7fa1505b009ac48bc53547569cc555b7e26). Set BEAT_SABER_147 to the game directory. From compat147 run Replay147.ps1 with -Compiler pointing to Roslyn csc.exe, -InputDll pointing to r1 and -OutputDll pointing to a new staging file. The full release correction applies directly to the original upstream DLL, without an r1 install. In the standard replay, Head toggles the translucent headset. The replay panel, sound and exit were tested on desktop with simulated VR UI. Headset verification is pending.
