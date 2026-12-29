#!/usr/bin/env python3
"""A stand-in for the desktop's RemoteDesktop portal, for scripts/test-wayland.sh only.
Hands out a real PipeWire stream (argv[1], a node's id) and writes every call to stdout."""
import os
import socket
import sys

from gi.repository import Gio, GLib

NODE = int(sys.argv[1])
XML = """<node>
<interface name="org.freedesktop.portal.RemoteDesktop">
 <method name="CreateSession"><arg type="a{sv}" direction="in"/><arg type="o" direction="out"/></method>
 <method name="SelectDevices"><arg type="o" direction="in"/><arg type="a{sv}" direction="in"/><arg type="o" direction="out"/></method>
 <method name="Start"><arg type="o" direction="in"/><arg type="s" direction="in"/><arg type="a{sv}" direction="in"/><arg type="o" direction="out"/></method>
 <method name="NotifyPointerMotionAbsolute"><arg type="o" direction="in"/><arg type="a{sv}" direction="in"/><arg type="u" direction="in"/><arg type="d" direction="in"/><arg type="d" direction="in"/></method>
 <method name="NotifyPointerButton"><arg type="o" direction="in"/><arg type="a{sv}" direction="in"/><arg type="i" direction="in"/><arg type="u" direction="in"/></method>
 <method name="NotifyPointerAxisDiscrete"><arg type="o" direction="in"/><arg type="a{sv}" direction="in"/><arg type="u" direction="in"/><arg type="i" direction="in"/></method>
 <method name="NotifyKeyboardKeysym"><arg type="o" direction="in"/><arg type="a{sv}" direction="in"/><arg type="i" direction="in"/><arg type="u" direction="in"/></method>
</interface>
<interface name="org.freedesktop.portal.ScreenCast">
 <method name="SelectSources"><arg type="o" direction="in"/><arg type="a{sv}" direction="in"/><arg type="o" direction="out"/></method>
 <method name="OpenPipeWireRemote"><arg type="o" direction="in"/><arg type="a{sv}" direction="in"/><arg type="h" direction="out"/></method>
</interface>
</node>"""
SESSION_XML = '<node><interface name="org.freedesktop.portal.Session"><method name="Close"/></interface></node>'
starts = 0


def say(*a):
    print(*a, flush=True)


def call(bus, sender, path, iface, method, args, inv):
    global starts
    a = args.unpack()
    if method.startswith("Notify"):
        say(method, *[round(x) if isinstance(x, float) else x for x in a[2:]])
        inv.return_value(None)
        return
    if method == "OpenPipeWireRemote":
        s = socket.socket(socket.AF_UNIX)
        s.connect(os.path.join(os.environ["XDG_RUNTIME_DIR"], "pipewire-0"))
        fds = Gio.UnixFDList.new()
        fds.append(s.fileno())
        inv.return_value_with_unix_fd_list(GLib.Variant("(h)", (0,)), fds)
        return
    opts = a[-1]
    me = sender[1:].replace(".", "_")
    results = {}
    if method == "CreateSession":
        h = f"/org/freedesktop/portal/desktop/session/{me}/{opts['session_handle_token']}"
        bus.register_object(h, Gio.DBusNodeInfo.new_for_xml(SESSION_XML).interfaces[0], lambda *c: (say("Close"), c[6].return_value(None)), None, None)
        results["session_handle"] = GLib.Variant("s", h)
    if method == "SelectDevices":
        say("SelectDevices", "types", opts["types"], "persist", opts["persist_mode"], "restore", opts.get("restore_token", "-"))
    if method == "Start":
        starts += 1
        results["restore_token"] = GLib.Variant("s", f"token-{starts}")
        results["devices"] = GLib.Variant("u", 3)
        results["streams"] = GLib.Variant("a(ua{sv})", [(NODE, {"size": GLib.Variant("(ii)", (1280, 800))})])
    req = f"/org/freedesktop/portal/desktop/request/{me}/{opts['handle_token']}"
    inv.return_value(GLib.Variant("(o)", (req,)))
    # Like a person who takes a moment.
    GLib.timeout_add(300 if method == "Start" else 1, lambda: bus.emit_signal(sender, req, "org.freedesktop.portal.Request", "Response", GLib.Variant("(ua{sv})", (0, results))) and False)


def ready(bus, _name):
    for i in Gio.DBusNodeInfo.new_for_xml(XML).interfaces:
        bus.register_object("/org/freedesktop/portal/desktop", i, call, None, None)


Gio.bus_own_name(Gio.BusType.SESSION, "org.freedesktop.portal.Desktop", Gio.BusNameOwnerFlags.NONE, ready, lambda *_: say("ready"), lambda *_: sys.exit("no bus name"))
GLib.MainLoop().run()
