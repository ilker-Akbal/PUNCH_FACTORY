"""Purely synthetic iOS descriptors; no real app keys, URL callbacks or user logins."""
import unittest
import plistlib
from client import validate, pin

class Clients(unittest.TestCase):
    def setUp(self):
        self.valid=dict(PROJECT_ID="punch-factory", GCM_SENDER_ID="414480143028",
                        GOOGLE_APP_ID="1:414480143028:ios:abcd23456712", IS_SIGNIN_ENABLED=True, IS_ANALYTICS_ENABLED=False, API_KEY="AIza"+"x"*35,
                        BUNDLE_ID="com.ilkerakbal.punchfactory",
                        CLIENT_ID="414480143028-fixture.apps.googleusercontent.com",
                        REVERSED_CLIENT_ID="com.googleusercontent.apps.414480143028-fixture")

    def test_descriptor(self):
        validate(plistlib.dumps(self.valid), pin(self.valid))
        with self.assertRaises(ValueError):
            validate(plistlib.dumps(self.valid))
        with self.assertRaises(ValueError):
            validate(plistlib.dumps({**self.valid,"GOOGLE_APP_ID":"1:414480143028:ios:abc123456789"}),pin(self.valid))

    def test_wrong_app_or_secret(self):
        for field in (*self.valid.keys(), "CLIENT_SECRET", "PRIVATE_KEY"):
            with self.subTest(field=field):
                with self.assertRaises(ValueError):
                    validate(plistlib.dumps({**self.valid,field:"invalid"}),pin(self.valid))

if __name__=='__main__':unittest.main()
