@echo off
chcp 65001 >nul
setlocal EnableExtensions

set "GODOT_EXE=C:\Users\alefi\Documents\Godot_v4.6.1-stable_win64.exe\Godot_v4.6.1-stable_win64_console.exe"
set "PROJECT_DIR=%~dp0"
if "%PROJECT_DIR:~-1%"=="\" set "PROJECT_DIR=%PROJECT_DIR:~0,-1%"

if not exist "%GODOT_EXE%" goto :ask_godot
goto :menu

:ask_godot
echo [WARNING] Godot console exe not found at:
echo   %GODOT_EXE%
echo.
set "GODOT_EXE="
set /p "GODOT_EXE=Drag and drop Godot *_console.exe here (or paste path): "
set "GODOT_EXE=%GODOT_EXE:"=%"
if not exist "%GODOT_EXE%" (
    echo [ERROR] File still not found: "%GODOT_EXE%"
    pause
    exit /b 1
)

:menu
set "MODE_FLAG="
set "EVAL_FLAG="
set "RR_FLAG="
set "MIRROR_FLAG="
set "REPLAY_FLAG="
set "TAG="
cls
echo ====================================================================
echo   Fate/Custom Wars - Bot Trainer Launcher
echo ====================================================================
echo.
echo   --- 1v1 MODES ---
echo   1. 1v1 Train Bot (fast, balanced genomes)
echo      Saves champion.json. pop=10, gens=5, 45 pairs/gen (450 matches)
echo.
echo   2. 1v1 Train Bot (all 105 servant pairs)
echo      Saves champion.json. pop=12, gens=3, 210 matches/gen (630 total)
echo.
echo   3. 1v1 Servant Balance and Elo Test (no training)
echo      Fixed champion. Saves servant_elo_report.json/.csv (630 matches)
echo.
echo   --- 2v2 MODES ---
echo   4. 2v2 Quick Duo and Support Test (no training)
echo      Fixed champion. 3 gens x 52 pairs x 2 = 312 matches (~5 min)
echo.
echo   5. 2v2 LARGE Training (ALL bots vs ALL bots!)
echo      Saves champion_2v2.json (keeps 1v1 champion.json safe!).
echo      pop=10 (45 bot pairs) x 2 mirrored = 90 matches/gen x 6 gens = 540 matches (~10 min)
echo.
echo   6. 2v2 FULL ALL-vs-ALL Eval (ALL 4,095 unique 2v2 matchups!)
echo      Fixed champion_2v2 (or champion). Option: 1 window or 4 parallel!
echo      4 cores: ~18 min (no mirror) / ~35 min (mirrored)
echo.
echo   --- OTHER ---
echo   7. Custom parameters
echo   0. Exit
echo.
set "CHOICE=5"
set /p "CHOICE=Select mode [5]: "

if "%CHOICE%"=="0" exit /b 0
if "%CHOICE%"=="1" goto :preset_1v1_fast
if "%CHOICE%"=="2" goto :preset_1v1_rr
if "%CHOICE%"=="3" goto :preset_1v1_eval
if "%CHOICE%"=="4" goto :preset_2v2_eval
if "%CHOICE%"=="5" goto :preset_2v2_train_large
if "%CHOICE%"=="6" goto :preset_2v2_full
if "%CHOICE%"=="7" goto :preset_custom
echo Invalid choice.
timeout /t 1 >nul
goto :menu

:preset_1v1_fast
set "POP=10"
set "GENS=5"
set "PAIRS=45"
set "MAX_ROUNDS=35"
set "SEED=42"
goto :ask_replay

:preset_1v1_rr
set "POP=12"
set "GENS=3"
set "PAIRS=105"
set "MAX_ROUNDS=35"
set "SEED=42"
set "RR_FLAG=--round-robin"
goto :ask_replay

:preset_1v1_eval
set "POP=2"
set "GENS=3"
set "PAIRS=105"
set "MAX_ROUNDS=35"
set "SEED=100"
set "EVAL_FLAG=--eval-servants"
goto :ask_replay

:preset_2v2_eval
set "POP=2"
set "GENS=3"
set "PAIRS=52"
set "MAX_ROUNDS=40"
set "SEED=77"
set "MODE_FLAG=--2v2"
set "EVAL_FLAG=--eval-servants"
goto :run_now

:preset_2v2_train_large
set "POP=10"
set "GENS=6"
set "PAIRS=45"
set "MAX_ROUNDS=40"
set "SEED=42"
set "MODE_FLAG=--2v2"
goto :run_now

:preset_2v2_full
echo.
echo 2v2 FULL covers all 4,095 unique non-overlapping matchups (C(15,4) x 3).
echo.
set "USE_NOMIRROR=n"
set /p "USE_NOMIRROR=Skip mirror swap (4,095 matches, 2x faster)? (y/n) [n]: "
if /I "%USE_NOMIRROR%"=="y" set "MIRROR_FLAG=--no-mirror"
if /I "%USE_NOMIRROR%"=="yes" set "MIRROR_FLAG=--no-mirror"
if /I "%USE_NOMIRROR%"=="д" set "MIRROR_FLAG=--no-mirror"

set "SHARDS=4"
set /p "SHARDS=Run in parallel windows: 1 or 4 [4]: "
if "%SHARDS%"=="1" goto :run_full_single

echo.
echo Launching 4 parallel windows (shards 1/4 .. 4/4)...
echo Reports will be saved as bot_weights/2v2_report_full_s1..s4.json
echo.
start "FCW-2v2-S1" "%GODOT_EXE%" --headless --no-header --path "%PROJECT_DIR%" res://tools/bot_trainer.tscn -- --fast-sim --eval-servants --2v2-full --gens=1 --max-rounds=40 --seed=77 --shard=1/4 --tag=full_s1 %MIRROR_FLAG%
start "FCW-2v2-S2" "%GODOT_EXE%" --headless --no-header --path "%PROJECT_DIR%" res://tools/bot_trainer.tscn -- --fast-sim --eval-servants --2v2-full --gens=1 --max-rounds=40 --seed=77 --shard=2/4 --tag=full_s2 %MIRROR_FLAG%
start "FCW-2v2-S3" "%GODOT_EXE%" --headless --no-header --path "%PROJECT_DIR%" res://tools/bot_trainer.tscn -- --fast-sim --eval-servants --2v2-full --gens=1 --max-rounds=40 --seed=77 --shard=3/4 --tag=full_s3 %MIRROR_FLAG%
start "FCW-2v2-S4" "%GODOT_EXE%" --headless --no-header --path "%PROJECT_DIR%" res://tools/bot_trainer.tscn -- --fast-sim --eval-servants --2v2-full --gens=1 --max-rounds=40 --seed=77 --shard=4/4 --tag=full_s4 %MIRROR_FLAG%
echo All 4 windows started! Wait until they all print "Done!" / close.
pause
exit /b 0

:run_full_single
set "POP=2"
set "GENS=1"
set "PAIRS=4095"
set "MAX_ROUNDS=40"
set "SEED=77"
set "MODE_FLAG=--2v2-full"
set "EVAL_FLAG=--eval-servants"
set "TAG=full"
goto :run_now

:preset_custom
echo.
echo Press Enter to keep default value in [brackets].
echo.

set "USE_2V2=y"
set /p "USE_2V2=Mode: 2v2 instead of 1v1? (y/n) [y]: "
if /I "%USE_2V2%"=="y" set "MODE_FLAG=--2v2"
if /I "%USE_2V2%"=="yes" set "MODE_FLAG=--2v2"
if /I "%USE_2V2%"=="д" set "MODE_FLAG=--2v2"

set "USE_EVAL=n"
set /p "USE_EVAL=Eval only (fixed champion, do NOT train)? (y/n) [n]: "
if /I "%USE_EVAL%"=="y" set "EVAL_FLAG=--eval-servants"
if /I "%USE_EVAL%"=="yes" set "EVAL_FLAG=--eval-servants"
if /I "%USE_EVAL%"=="д" set "EVAL_FLAG=--eval-servants"

set "POP=2"
if "%EVAL_FLAG%"=="" (
    set "POP=10"
    set /p "POP=Bot population size (min 2) [10]: "
)

set "GENS=6"
set /p "GENS=Generations / full cycles [6]: "

if "%MODE_FLAG%"=="" if "%EVAL_FLAG%"=="" (
    set "USE_RR=n"
    set /p "USE_RR=1v1 round-robin - every servant vs every servant? (y/n) [n]: "
    if /I "%USE_RR%"=="y" set "RR_FLAG=--round-robin"
    if /I "%USE_RR%"=="yes" set "RR_FLAG=--round-robin"
    if /I "%USE_RR%"=="д" set "RR_FLAG=--round-robin"
)

if "%MODE_FLAG%"=="" (
    set "PAIRS=45"
    if "%RR_FLAG%"=="" if "%EVAL_FLAG%"=="" set /p "PAIRS=Pairs per generation (x2 mirrored) [45]: "
    set "MAX_ROUNDS=35"
    set /p "MAX_ROUNDS=Max rounds per match [35]: "
) else (
    set "PAIRS=52"
    if "%EVAL_FLAG%"=="" set "PAIRS=45"
    set /p "PAIRS=2v2 pairs per generation (x2 mirrored) [%PAIRS%]: "
    set "MAX_ROUNDS=40"
    set /p "MAX_ROUNDS=Max rounds per match [40]: "
)

set "SEED=42"
set /p "SEED=RNG seed [42]: "

set "TAG="
set /p "TAG=Optional report suffix tag (empty = none): "

if "%MODE_FLAG%"=="" goto :ask_replay
goto :run_now

:ask_replay
echo.
set "REC_REPLAY=n"
set /p "REC_REPLAY=Record 1v1 .jsonl replays to replays/ ? (y/n) [n]: "
if /I "%REC_REPLAY%"=="y" set "REPLAY_FLAG=--record-replays"
if /I "%REC_REPLAY%"=="yes" set "REPLAY_FLAG=--record-replays"
if /I "%REC_REPLAY%"=="д" set "REPLAY_FLAG=--record-replays"

:run_now
set "EXTRA_ARGS=--fast-sim --pop=%POP% --gens=%GENS% --max-rounds=%MAX_ROUNDS% --seed=%SEED%"
if not "%MODE_FLAG%"=="" set "EXTRA_ARGS=%EXTRA_ARGS% %MODE_FLAG%"
if not "%EVAL_FLAG%"=="" set "EXTRA_ARGS=%EXTRA_ARGS% %EVAL_FLAG%"
if not "%RR_FLAG%"=="" set "EXTRA_ARGS=%EXTRA_ARGS% %RR_FLAG%"
if not "%MIRROR_FLAG%"=="" set "EXTRA_ARGS=%EXTRA_ARGS% %MIRROR_FLAG%"

if "%MODE_FLAG%"=="" (
    if "%RR_FLAG%"=="" if "%EVAL_FLAG%"=="" set "EXTRA_ARGS=%EXTRA_ARGS% --pairs=%PAIRS%"
) else (
    if not "%MODE_FLAG%"=="--2v2-full" set "EXTRA_ARGS=%EXTRA_ARGS% --pairs=%PAIRS%"
)

if not "%TAG%"=="" set "EXTRA_ARGS=%EXTRA_ARGS% --tag=%TAG%"
if not "%REPLAY_FLAG%"=="" set "EXTRA_ARGS=%EXTRA_ARGS% %REPLAY_FLAG%"

echo.
echo Running command:
echo "%GODOT_EXE%" --headless --no-header --path "%PROJECT_DIR%" res://tools/bot_trainer.tscn -- %EXTRA_ARGS%
echo.

"%GODOT_EXE%" --headless --no-header --path "%PROJECT_DIR%" res://tools/bot_trainer.tscn -- %EXTRA_ARGS%

echo.
echo Finished. Press any key to exit.
pause >nul
endlocal