"""Verify the exact Sparkle feed and DMG before sending either to Pages."""
import base64
import os
import plistlib
import re
import sys
import xml.etree.ElementTree as ET
from pathlib import Path

from cryptography.hazmat.primitives.asymmetric.ed25519 import Ed25519PublicKey


def verify(directory, plist):
    info = plistlib.loads(plist.read_bytes())
    key = Ed25519PublicKey.from_public_bytes(base64.b64decode(info['SUPublicEDKey'], validate=True))
    data = (directory / 'appcast.xml').read_bytes()
    xml, _, footer = data.rpartition(b'<!-- sparkle-signatures:')
    signature = re.fullmatch(rb'\s*edSignature: (\S+)\s+length: (\d+)\s*-->\s*', footer)
    if not signature or int(signature[2]) != len(xml):
        raise ValueError('Missing or incomplete signed update feed')
    key.verify(base64.b64decode(signature[1], validate=True), xml)
    ns = '{http://www.andymatuschak.org/xml-namespaces/sparkle}'
    channel = ET.fromstring(xml).find('channel')
    item, = channel.findall('item')
    enclosure, = item.findall('enclosure')
    disk = directory / 'Grain-0.9.dmg'
    version = info['CFBundleShortVersionString']
    url = f'https://github.com/appsicle/grain/releases/download/v{version}/{disk.name}'
    if (channel.findtext(ns + 'bundleIdentifier') != info['CFBundleIdentifier']
            or item.findtext(ns + 'version') != info['CFBundleVersion']
            or item.findtext(ns + 'shortVersionString') != version
            or item.findtext(ns + 'minimumSystemVersion') != info['LSMinimumSystemVersion']
            or enclosure.get('url') != url or int(enclosure.get('length')) != disk.stat().st_size):
        raise ValueError('Update feed does not match the release')
    key.verify(base64.b64decode(enclosure.attrib[ns + 'edSignature'], validate=True), disk.read_bytes())
    print('Signed update verified', version, info['CFBundleVersion'])
    return url, disk


if __name__ == '__main__':
    url, disk = verify(Path('web'), Path(os.environ.get('GRAIN_INFO_PLIST', '../../Info.plist')))
    if '--live' in sys.argv:
        import requests
        response = requests.get(url, timeout=60)
        response.raise_for_status()
        if response.content != disk.read_bytes():
            raise ValueError('The GitHub release download differs from the signed disk image')
