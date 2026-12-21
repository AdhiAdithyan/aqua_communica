"""Test-harness helper (local seeded DB only): raise real alerts, complete the newest pump command."""
import django, os, sys
os.environ["DJANGO_SETTINGS_MODULE"] = "live_settings"
django.setup()
from apps.core.models.tank import Tank
from apps.data_api import alerts, commands
from apps.data_api.models import PumpCommand
op = sys.argv[1]
if op == "raise_alerts":
    alerts.evaluate_tank(Tank.objects.get(name="Home"))
    print("alerts raised")
elif op == "complete_latest":
    cmd = PumpCommand.objects.filter(state=PumpCommand.State.SENT).order_by("-created_at").first()
    if cmd:
        commands.complete_command(cmd, 0, left_s=600)
    print("completed", cmd.pk if cmd else None)
if op == "clear_sessions":
    from apps.core.models.customuser import CustomUser
    CustomUser.objects.update(session_id=None)
    print("sessions cleared")
if op == "fresh_record":
    # A new receive of the seeded transmitter, as the gateway would send it.
    import uuid
    from apps.mqtt.models import GatewayRecord
    seq = GatewayRecord.objects.order_by("-id").values_list("sequence", flat=True).first() or 0
    GatewayRecord.objects.create(gateway_uid="40000001", tx_uid="10000001", session=1,
                                 sequence=seq + 1, raw="00" * 24, j=seq + 1, msg_id=seq + 1,
                                 level=62, inlet_flow=True, pattern_fault=False,
                                 battery_pct=80, battery_mv=3050, registered=True)
    print("fresh record", seq + 1)
if op == "stale_record":
    # Age the newest record past the 600 s rule, then evaluate the alerts.
    from datetime import timedelta
    from django.utils import timezone
    from apps.mqtt.models import GatewayRecord
    GatewayRecord.objects.filter(tx_uid="10000001").update(received_at=timezone.now() - timedelta(seconds=900))
    from apps.data_api.models import Alert
    Alert.objects.filter(tank__name="Home").delete()  # test data: a fresh alert each run
    alerts.evaluate_tank(Tank.objects.get(name="Home"))
    print("stale")
