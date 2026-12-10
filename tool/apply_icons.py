#!/usr/bin/env python3
"""Aplica o ícone do SketchCAD nas pastas de plataforma geradas por
`flutter create` (Android, Windows e Linux). Rode na raiz do projeto, depois
do `flutter create`:

    pip install pillow
    python3 tool/apply_icons.py

Só mexe em arquivos de ícone (e, no Linux, adiciona o ícone da janela).
"""
import os
import sys

from PIL import Image

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
ICON = os.path.join(ROOT, "assets", "icon", "icon.png")
FOREGROUND = os.path.join(ROOT, "assets", "icon", "foreground.png")
BACKGROUND = "#2F6FED"


def resized(path, size):
    return Image.open(path).convert("RGBA").resize((size, size), Image.LANCZOS)


def android():
    res = os.path.join(ROOT, "android", "app", "src", "main", "res")
    if not os.path.isdir(res):
        print("android/: não encontrado, pulando")
        return
    legacy = {"mdpi": 48, "hdpi": 72, "xhdpi": 96, "xxhdpi": 144, "xxxhdpi": 192}
    adaptive = {"mdpi": 108, "hdpi": 162, "xhdpi": 216, "xxhdpi": 324, "xxxhdpi": 432}
    for density, size in legacy.items():
        folder = os.path.join(res, f"mipmap-{density}")
        os.makedirs(folder, exist_ok=True)
        resized(ICON, size).save(os.path.join(folder, "ic_launcher.png"))
    for density, size in adaptive.items():
        folder = os.path.join(res, f"mipmap-{density}")
        os.makedirs(folder, exist_ok=True)
        resized(FOREGROUND, size).save(os.path.join(folder, "ic_launcher_foreground.png"))
    anydpi = os.path.join(res, "mipmap-anydpi-v26")
    os.makedirs(anydpi, exist_ok=True)
    with open(os.path.join(anydpi, "ic_launcher.xml"), "w", encoding="utf-8") as f:
        f.write(
            '<?xml version="1.0" encoding="utf-8"?>\n'
            '<adaptive-icon xmlns:android="http://schemas.android.com/apk/res/android">\n'
            '    <background android:drawable="@color/ic_launcher_background"/>\n'
            '    <foreground android:drawable="@mipmap/ic_launcher_foreground"/>\n'
            '</adaptive-icon>\n'
        )
    values = os.path.join(res, "values")
    os.makedirs(values, exist_ok=True)
    with open(os.path.join(values, "ic_launcher_background.xml"), "w", encoding="utf-8") as f:
        f.write(
            '<?xml version="1.0" encoding="utf-8"?>\n'
            "<resources>\n"
            f'    <color name="ic_launcher_background">{BACKGROUND}</color>\n'
            "</resources>\n"
        )
    print("android: ícones aplicados")


def windows():
    folder = os.path.join(ROOT, "windows", "runner", "resources")
    if not os.path.isdir(folder):
        print("windows/: não encontrado, pulando")
        return
    sizes = [(16, 16), (24, 24), (32, 32), (48, 48), (64, 64), (128, 128), (256, 256)]
    Image.open(ICON).convert("RGBA").save(os.path.join(folder, "app_icon.ico"), format="ICO", sizes=sizes)
    print("windows: app_icon.ico aplicado")


LINUX_SNIPPET = """
  {
    // Ícone da janela (SketchCAD): lido de data/flutter_assets ao lado do executável.
    g_autofree gchar* exe_path = g_file_read_link("/proc/self/exe", nullptr);
    if (exe_path != nullptr) {
      g_autofree gchar* exe_dir = g_path_get_dirname(exe_path);
      g_autofree gchar* icon_path = g_build_filename(
          exe_dir, "data", "flutter_assets", "assets", "icon", "icon.png", nullptr);
      gtk_window_set_icon_from_file(window, icon_path, nullptr);
    }
  }
"""


def linux():
    path = os.path.join(ROOT, "linux", "runner", "my_application.cc")
    if not os.path.isfile(path):
        print("linux/: não encontrado, pulando")
        return
    text = open(path, encoding="utf-8").read()
    if "flutter_assets\", \"assets\", \"icon\"" in text:
        print("linux: ícone da janela já aplicado")
        return
    anchor = "gtk_window_set_default_size(window, 1280, 720);"
    if anchor not in text:
        print("linux: âncora não encontrada em my_application.cc, ícone da janela não aplicado")
        return
    text = text.replace(anchor, anchor + "\n" + LINUX_SNIPPET, 1)
    open(path, "w", encoding="utf-8").write(text)
    print("linux: ícone da janela aplicado")


if __name__ == "__main__":
    android()
    windows()
    linux()
    sys.exit(0)
