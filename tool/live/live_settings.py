from backend.test_settings import *  # noqa
import os
DATABASES = {"default": {"ENGINE": "django.db.backends.sqlite3", "NAME": os.environ["LIVE_DB"]}}
AUTH_THROTTLE_ENABLED = False
PUMP_COMMANDS_ENABLED = True
BLE_APP_KEY_HEX = "00112233445566778899aabbccddeeff"
ALLOWED_HOSTS = ["*"]
EMAIL_BACKEND = "django.core.mail.backends.console.EmailBackend"
DEFAULT_FROM_EMAIL = "noreply@localhost"
