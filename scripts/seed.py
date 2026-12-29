import json
import subprocess
import sys

sim, bundle = sys.argv[1:3]

holdings = {
    "Novo-Nordisk": (60, 268.0),
    "DSV": (12, 1420.0),
    "Vestas-Wind-Systems": (90, 131.5),
    "Orsted": (110, 118.0),
    "Pandora": (10, 985.0),
    "Zealand-Pharma": (35, 402.0),
}


def simctl(*arguments):
    subprocess.run(["xcrun", "simctl", *arguments], check=True, stdout=subprocess.DEVNULL)


container = subprocess.run(["xcrun", "simctl", "get_app_container", sim, bundle, "data"], check=True, capture_output=True, text=True).stdout.strip()
settings = f"{container}/Library/Preferences/{bundle}"


def write(key, *value):
    simctl("spawn", sim, "defaults", "write", settings, key, *value)


def data(value):
    return "-data", json.dumps(value).encode().hex()


write("welcomeSeen", "-bool", "true")
write("newsStocksOnly", "-bool", "false")
write("chartTools", "-bool", "false")
write("hcaMode", "-string", "presentations")
write("companyBoardGroup", "-string", "clients")
write("radarHoldings", *data({
    slug: {"slug": slug, "shares": shares, "buyPrice": price, "currency": "DKK"}
    for slug, (shares, price) in holdings.items()
}))
subprocess.run(["xcrun", "simctl", "launch", sim, bundle, "-open", "account/sample", "-demoData", "1"], check=True, stdout=subprocess.DEVNULL)
subprocess.run(["sleep", "14"])
simctl("terminate", sim, bundle)
