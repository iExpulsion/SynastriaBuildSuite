"""Copies the MaterialCraftUI style kit into SynastriaBuildSuite/UI/Style.lua, and the Cognac, Classic, Material Glass and DragonUI skins into
SynastriaBuildSuite/UI/Skins.

    py -I -X utf8 tools/sync_style.py

MATERIALCRAFTUI overrides where the MaterialCraftUI repo is (default: next to this repo).
"""
import os, runpy, sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
LIB = os.environ.get('MATERIALCRAFTUI', os.path.join(ROOT, '..', 'MaterialCraftUI'))
sys.argv = [sys.argv[0], ROOT, 'SynastriaBuildSuite', 'Cognac', 'Classic', 'MaterialGlass', 'DragonUI']
runpy.run_path(os.path.join(LIB, 'tools', 'sync_style.py'), run_name='__main__')
