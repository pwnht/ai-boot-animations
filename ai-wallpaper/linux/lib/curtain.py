#!/usr/bin/env python3
"""Zero-flash X11 unlock curtain for Raspberry Pi 5.

Staged directly below xsecurelock's topmost cover window (via XRestackWindows) so that when
xsecurelock exits on unlock, the desktop never flashes before mpv paints frame 0 of intro.mp4.
Receives SIGUSR1 on unlock, waits until the ai-wallpaper-intro window maps (or max 2.5s), then exits.
"""
import ctypes
import os
import signal
import sys
import time

CWOverrideRedirect = 1 << 9
CWBackPixel = 1 << 1
InputOutput = 1
IsViewable = 2


class XSetWindowAttributes(ctypes.Structure):
    _fields_ = [
        ("background_pixmap", ctypes.c_ulong),
        ("background_pixel", ctypes.c_ulong),
        ("border_pixmap", ctypes.c_ulong),
        ("border_pixel", ctypes.c_ulong),
        ("bit_gravity", ctypes.c_int),
        ("win_gravity", ctypes.c_int),
        ("backing_store", ctypes.c_int),
        ("backing_planes", ctypes.c_ulong),
        ("backing_pixel", ctypes.c_ulong),
        ("save_under", ctypes.c_int),
        ("event_mask", ctypes.c_long),
        ("do_not_propagate_mask", ctypes.c_long),
        ("override_redirect", ctypes.c_int),
        ("colormap", ctypes.c_ulong),
        ("cursor", ctypes.c_ulong),
    ]


class XWindowAttributes(ctypes.Structure):
    _fields_ = [
        ("x", ctypes.c_int),
        ("y", ctypes.c_int),
        ("width", ctypes.c_int),
        ("height", ctypes.c_int),
        ("border_width", ctypes.c_int),
        ("depth", ctypes.c_int),
        ("visual", ctypes.c_void_p),
        ("root", ctypes.c_ulong),
        ("c_class", ctypes.c_int),
        ("bit_gravity", ctypes.c_int),
        ("win_gravity", ctypes.c_int),
        ("backing_store", ctypes.c_int),
        ("backing_planes", ctypes.c_ulong),
        ("backing_pixel", ctypes.c_ulong),
        ("save_under", ctypes.c_int),
        ("colormap", ctypes.c_ulong),
        ("map_installed", ctypes.c_int),
        ("map_state", ctypes.c_int),
        ("all_event_masks", ctypes.c_long),
        ("your_event_mask", ctypes.c_long),
        ("do_not_propagate_mask", ctypes.c_long),
        ("override_redirect", ctypes.c_int),
        ("screen", ctypes.c_void_p),
    ]


class XClassHint(ctypes.Structure):
    _fields_ = [
        ("res_name", ctypes.c_char_p),
        ("res_class", ctypes.c_char_p),
    ]


def setup_x11():
    x11 = ctypes.CDLL("libX11.so.6")
    x11.XOpenDisplay.argtypes = [ctypes.c_char_p]
    x11.XOpenDisplay.restype = ctypes.c_void_p
    x11.XDefaultScreen.argtypes = [ctypes.c_void_p]
    x11.XRootWindow.argtypes = [ctypes.c_void_p, ctypes.c_int]
    x11.XRootWindow.restype = ctypes.c_ulong
    x11.XDisplayWidth.argtypes = [ctypes.c_void_p, ctypes.c_int]
    x11.XDisplayHeight.argtypes = [ctypes.c_void_p, ctypes.c_int]
    x11.XBlackPixel.argtypes = [ctypes.c_void_p, ctypes.c_int]
    x11.XBlackPixel.restype = ctypes.c_ulong
    x11.XCreateWindow.argtypes = [
        ctypes.c_void_p, ctypes.c_ulong,
        ctypes.c_int, ctypes.c_int, ctypes.c_uint, ctypes.c_uint,
        ctypes.c_uint, ctypes.c_int, ctypes.c_uint, ctypes.c_void_p,
        ctypes.c_ulong, ctypes.POINTER(XSetWindowAttributes),
    ]
    x11.XCreateWindow.restype = ctypes.c_ulong
    x11.XMapWindow.argtypes = [ctypes.c_void_p, ctypes.c_ulong]
    x11.XRestackWindows.argtypes = [ctypes.c_void_p, ctypes.POINTER(ctypes.c_ulong), ctypes.c_int]
    x11.XQueryTree.argtypes = [
        ctypes.c_void_p, ctypes.c_ulong,
        ctypes.POINTER(ctypes.c_ulong), ctypes.POINTER(ctypes.c_ulong),
        ctypes.POINTER(ctypes.POINTER(ctypes.c_ulong)), ctypes.POINTER(ctypes.c_uint),
    ]
    x11.XGetWindowAttributes.argtypes = [ctypes.c_void_p, ctypes.c_ulong, ctypes.POINTER(XWindowAttributes)]
    x11.XGetClassHint.argtypes = [ctypes.c_void_p, ctypes.c_ulong, ctypes.POINTER(XClassHint)]
    x11.XFree.argtypes = [ctypes.c_void_p]
    x11.XFlush.argtypes = [ctypes.c_void_p]
    x11.XDestroyWindow.argtypes = [ctypes.c_void_p, ctypes.c_ulong]
    x11.XCloseDisplay.argtypes = [ctypes.c_void_p]
    return x11


def query_children(x11, dpy, parent):
    root_ret = ctypes.c_ulong()
    parent_ret = ctypes.c_ulong()
    children_ptr = ctypes.POINTER(ctypes.c_ulong)()
    nchildren = ctypes.c_uint()
    if not x11.XQueryTree(dpy, parent, ctypes.byref(root_ret), ctypes.byref(parent_ret), ctypes.byref(children_ptr), ctypes.byref(nchildren)):
        return []
    try:
        return [children_ptr[i] for i in range(nchildren.value)]
    finally:
        if children_ptr:
            x11.XFree(children_ptr)


def find_viewable_instance(x11, dpy, parent, target_bytes, depth=0):
    if depth > 3:
        return 0
    for w in reversed(query_children(x11, dpy, parent)):
        attrs = XWindowAttributes()
        if not x11.XGetWindowAttributes(dpy, w, ctypes.byref(attrs)):
            continue
        if attrs.map_state != IsViewable:
            continue
        hint = XClassHint()
        if x11.XGetClassHint(dpy, w, ctypes.byref(hint)):
            name = hint.res_name or b""
            if hint.res_name:
                x11.XFree(ctypes.cast(hint.res_name, ctypes.c_void_p))
            if hint.res_class:
                x11.XFree(ctypes.cast(hint.res_class, ctypes.c_void_p))
            if name == target_bytes:
                return w
        sub = find_viewable_instance(x11, dpy, w, target_bytes, depth + 1)
        if sub:
            return sub
    return 0


def main():
    unlocked = False
    stop = False

    def on_usr1(_signum, _frame):
        nonlocal unlocked
        unlocked = True

    def on_term(_signum, _frame):
        nonlocal stop
        stop = True

    signal.signal(signal.SIGUSR1, on_usr1)
    signal.signal(signal.SIGTERM, on_term)
    signal.signal(signal.SIGINT, on_term)

    x11 = setup_x11()
    disp_name = os.environ.get("DISPLAY", ":0").encode()
    dpy = x11.XOpenDisplay(disp_name)
    if not dpy:
        return 1

    scr = x11.XDefaultScreen(dpy)
    root = x11.XRootWindow(dpy, scr)
    w = x11.XDisplayWidth(dpy, scr)
    h = x11.XDisplayHeight(dpy, scr)

    # Capture existing topmost viewable override-redirect windows (xsecurelock / i3lock)
    top_windows = []
    for child in reversed(query_children(x11, dpy, root)):
        attrs = XWindowAttributes()
        if x11.XGetWindowAttributes(dpy, child, ctypes.byref(attrs)):
            if attrs.map_state == IsViewable and attrs.override_redirect:
                top_windows.append(child)

    sw = XSetWindowAttributes()
    sw.background_pixel = x11.XBlackPixel(dpy, scr)
    sw.override_redirect = 1

    win = x11.XCreateWindow(
        dpy, root, 0, 0, w, h, 0, 0, InputOutput, None,
        CWBackPixel | CWOverrideRedirect, ctypes.byref(sw),
    )
    x11.XMapWindow(dpy, win)

    # Place curtain directly below locker's override-redirect windows (above all desktop windows)
    if top_windows:
        order = top_windows + [win]
        arr = (ctypes.c_ulong * len(order))(*order)
        x11.XRestackWindows(dpy, arr, len(order))
    x11.XFlush(dpy)

    try:
        # Phase 1: wait silently beneath locker until SIGUSR1 (unlock) or SIGTERM
        while not unlocked and not stop:
            time.sleep(0.05)

        if stop:
            return 0

        # Phase 2: unlocked! Hold black cover until mpv (ai-wallpaper-intro) is mapped and painted (max 2.5s)
        deadline = time.monotonic() + 2.5
        while not stop and time.monotonic() < deadline:
            intro_win = find_viewable_instance(x11, dpy, root, b"ai-wallpaper-intro")
            if intro_win:
                time.sleep(0.18)
                break
            time.sleep(0.03)
    finally:
        x11.XDestroyWindow(dpy, win)
        x11.XFlush(dpy)
        x11.XCloseDisplay(dpy)
    return 0


if __name__ == "__main__":
    sys.exit(main())
