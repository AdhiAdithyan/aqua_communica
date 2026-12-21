# Live app test: local harness

Runs `integration_test/live_app_test.dart` on a device against a local copy of the
AQUA backend. Test data only: nothing here touches a real server.

The backend source is not in this repository. Set `LIVE_BACKEND` to its folder.

## Setup (once)

1. Python 3.12 venv with the backend's `requirements.txt`; call it `<python>`.
2. `live_settings.py` (in this folder) sets sqlite, console e-mail (the login code
   is written to `server.log`), no auth throttling, pump commands on and a test BLE
   key. It is imported through `PYTHONPATH`, so nothing is copied into the backend.
3. Migrate and seed an empty database from the backend folder:

       cd <backend dir>
       export LIVE_DB=<this folder>/live.sqlite3 PYTHONPATH=<backend dir>:<this folder>
       <python> manage.py migrate --settings=live_settings
       <python> <this folder>/seed.py

## Run

    # terminal 1: backend on all interfaces (device reaches the Mac as 10.0.2.2)
    cd <backend dir> && LIVE_DB=<...>/live.sqlite3 PYTHONPATH=<backend>:<this folder> \
      python manage.py runserver 0.0.0.0:8000 --noreload --settings=live_settings > <this folder>/server.log 2>&1

    # terminal 2: harness
    LIVE_BACKEND=<backend dir> python harness.py

    # terminal 3: device test (Android emulator; a debug build allows cleartext http)
    flutter test integration_test/live_app_test.dart -d emulator-5554 --flavor customer \
      --dart-define=API_ORIGIN=http://10.0.2.2:8000 --dart-define=LIVE_HARNESS_URL=http://10.0.2.2:9000

Keep the emulator awake (`adb shell svc power stayon true`), or the test hangs.
Seeded logins use password `pw-12345`. The one-time code is read from `server.log`.
