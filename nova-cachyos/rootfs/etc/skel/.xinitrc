#!/bin/sh
# NOVAOS: run the Xfce desktop inside a fresh D-Bus session.
exec dbus-run-session -- startxfce4
