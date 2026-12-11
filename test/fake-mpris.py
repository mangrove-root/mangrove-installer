#!/usr/bin/env python3
"""Fake MPRIS music player for the headless test session."""
import sys
from gi.repository import Gio, GLib
XML = """<node>
<interface name='org.mpris.MediaPlayer2'><property name='Identity' type='s' access='read'/><property name='DesktopEntry' type='s' access='read'/><property name='CanQuit' type='b' access='read'/><property name='CanRaise' type='b' access='read'/><property name='HasTrackList' type='b' access='read'/></interface>
<interface name='org.mpris.MediaPlayer2.Player'><method name='PlayPause'/><method name='Next'/><method name='Previous'/><method name='Play'/><method name='Pause'/><method name='Stop'/>
<property name='PlaybackStatus' type='s' access='read'/><property name='Metadata' type='a{sv}' access='read'/><property name='Position' type='x' access='read'/><property name='Volume' type='d' access='read'/><property name='Rate' type='d' access='read'/><property name='CanPlay' type='b' access='read'/><property name='CanPause' type='b' access='read'/><property name='CanGoNext' type='b' access='read'/><property name='CanGoPrevious' type='b' access='read'/><property name='CanControl' type='b' access='read'/><property name='CanSeek' type='b' access='read'/></interface></node>"""
art = sys.argv[1] if len(sys.argv) > 1 else ""
def prop(iface, name):
    v = GLib.Variant
    if iface.endswith("Player"):
        return {"PlaybackStatus": v("s", "Playing"), "Position": v("x", 83000000), "Volume": v("d", 1.0), "Rate": v("d", 1.0),
                "Metadata": v("a{sv}", {"mpris:trackid": v("o", "/t/1"), "mpris:length": v("x", 214000000), "xesam:title": v("s", "Like You Do"), "xesam:artist": v("as", ["BluNites"]), "mpris:artUrl": v("s", art)}),
                "CanPlay": v("b", True), "CanPause": v("b", True), "CanGoNext": v("b", True), "CanGoPrevious": v("b", True), "CanControl": v("b", True), "CanSeek": v("b", True)}[name]
    return {"Identity": v("s", "Spotify"), "DesktopEntry": v("s", "spotify"), "CanQuit": v("b", False), "CanRaise": v("b", False), "HasTrackList": v("b", False)}[name]
def on_bus(conn, _name):
    for i in Gio.DBusNodeInfo.new_for_xml(XML).interfaces:
        conn.register_object("/org/mpris/MediaPlayer2", i, lambda c, s, p, f, m, a, inv: inv.return_value(None), lambda c, s, p, iface, name: prop(iface, name), None)
Gio.bus_own_name(Gio.BusType.SESSION, "org.mpris.MediaPlayer2.spotify", 0, on_bus, None, None)
GLib.MainLoop().run()
