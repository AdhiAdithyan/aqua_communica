"""Seeds the local live-test database: customers, staff, devices, a tank with a
fresh record. Run once on an empty database (see tool/live/README.md).
Local test data only."""
import datetime, os
import django
os.environ["DJANGO_SETTINGS_MODULE"] = "live_settings"
django.setup()
from datetime import timedelta
from django.utils import timezone
from apps.core.models.customuser import CustomUser
from apps.core.models.device import Devices, DeviceType
from apps.core.models.tank import Tank, TankDevice
from apps.mqtt.models import GatewayConnection, GatewayRecord
Role = CustomUser.Role
TX, RX, GW = 0x10000001, 0x50000001, 0x40000001
# Device secret: 64 capital hex digits (the server checks it).
SECRET = "0123456789ABCDEF" * 4
u = CustomUser.objects.create_user(email="parent@example.com", password="pw-12345", role=Role.PARENT_USER, is_verified=True)
p = u.user_profile
tx = Devices.objects.create(serial_number="SN-TX-1", secert_code=SECRET, device_type=DeviceType.TRANSMITTER, uid32=TX, user_profile=p)
rx = Devices.objects.create(serial_number="SN-RX-1", secert_code=SECRET, device_type=DeviceType.RECEIVER, uid32=RX, user_profile=p)
gw = Devices.objects.create(serial_number="SN-GW-1", secert_code=SECRET, device_type=DeviceType.GATEWAY, uid32=GW, user_profile=p)
t = Tank.objects.create(name="Home", location="Thrissur", user_profile=p, transmitter=tx, capacity_litres=1000, is_active=True)
for d in (tx, rx, gw):
    TankDevice.objects.create(tank=t, device=d)
r = GatewayRecord.objects.create(gateway_uid="40000001", tx_uid="10000001", session=1, sequence=1, raw="00"*24, j=1, msg_id=1, level=62, inlet_flow=True, pattern_fault=False, battery_pct=80, battery_mv=3050, registered=True)
GatewayRecord.objects.filter(pk=r.pk).update(received_at=timezone.now() - timedelta(seconds=10))
GatewayConnection.objects.create(gateway_uid="40000001", online=True, last_conn_at=timezone.now(), firmware="1.2.3") if hasattr(GatewayConnection, "firmware") else None
print("tank", t.pk, "profile", p.pk, "tx", tx.uid32, "rx", rx.uid32)

from django.utils import timezone
from apps.core.models.customuser import CustomUser
from apps.core.models.device import Devices, DeviceType
from apps.core.models.tank import Tank, TankDevice
from apps.core.models.profiles import UserProfile
Role = CustomUser.Role
today = timezone.localdate()
PW = "pw-12345"
def user(email, role, **kw):
    u = CustomUser.objects.filter(email=email).first()
    if u is None:
        u = CustomUser.objects.create_user(email=email, password=PW, role=role, is_verified=True, **kw)
    return u
def activate(profile, district="Thrissur"):
    profile.is_profile_active = True
    profile.district = district
    profile.validity_from_date = today - datetime.timedelta(days=1)
    profile.validity_to_date = today + datetime.timedelta(days=365)
    profile.save()
dealer = user("dealer@example.com", Role.DEALER)
executive = user("executive@example.com", Role.EXECUTIVE, district="Thrissur")
production = user("production@example.com", Role.PRODUCTION)
de = user("dealerexec@example.com", Role.DEALER_EXECUTIVE, dealer=dealer, district="Thrissur")
# customer 2: allocated to the dealer, with one tank and devices
c2 = user("customer2@example.com", Role.PARENT_USER)
p2 = c2.user_profile
activate(p2)
c2.dealer = dealer; c2.save()
tx2 = Devices.objects.create(serial_number="SN-TX-2", secert_code=SECRET, device_type=DeviceType.TRANSMITTER, uid32=0x10000002, user_profile=p2)
t2 = Tank.objects.create(name="Farm", location="Kochi", user_profile=p2, transmitter=tx2, capacity_litres=2000, is_active=True)
TankDevice.objects.create(tank=t2, device=tx2)
for u in (dealer, executive, production, de):
    p = u.user_profile if hasattr(u, "user_profile") else None
    if p is not None:
        activate(p, district=u.district or "Thrissur")
# parent profile (customer 1) active with validity
p1 = CustomUser.objects.get(email="parent@example.com").user_profile
activate(p1)
# child user of parent 1
user("child@example.com", Role.CHILD_USER, parent_profile=CustomUser.objects.get(email="parent@example.com"))
print("ok", CustomUser.objects.count(), UserProfile.objects.count())

from django.utils import timezone
from apps.core.models.customuser import CustomUser
from apps.core.models.profiles import DealerProfile
today = timezone.localdate()
d = CustomUser.objects.get(email="dealer@example.com")
dp, created = DealerProfile.objects.get_or_create(user=d, defaults=dict(profile_id="DLR-1", first_name="Dealer", last_name="One"))
dp.is_profile_active = True
dp.district = "Thrissur"
dp.validity_from_date = today - datetime.timedelta(days=1)
dp.validity_to_date = today + datetime.timedelta(days=365)
dp.save()
print("dealer profile", dp.pk, created)

# Roles the apps must turn away (technician) or refuse (superadmin).
for email, role in [("technician@example.com", Role.TECHNICIAN), ("superadmin@example.com", Role.SUPERADMIN)]:
    if not CustomUser.objects.filter(email=email).exists():
        CustomUser.objects.create_user(email=email, password=PW, role=role, is_verified=True)
