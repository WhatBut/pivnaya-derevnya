"""Указатель на актуальный пайплайн 3D-атласа земли.

Начиная с перевода карты на 3D-стиль атлас ``assets/tiles/terrain_atlas.png``
рендерится в Blender из восьми объёмных тайлов.  Этот файл оставлен на случай,
если кто-то по привычке запустит старую команду: он не перезаписывает новый
атлас плоской векторной графикой, а печатает нужные команды.

Прежний векторный генератор сохранён для истории в
``blender/legacy_generate_terrain_atlas_vector.py``.  Запускать его следует
только в отдельную копию проекта: он перезапишет текущий атлас.

Актуальная сборка::

    blender --background --factory-startup --python blender/build_map_3d_assets.py
    python blender/finalize_3d_art.py

Только атлас земли (без пересборки площади, деревьев и кашпо) можно получить,
запустив полный скрипт карты: он занимает несколько минут из-за рендера
площади 4096 × 4096.  Сами тайлы рендерятся первыми и уже через минуту лежат
в ``blender/renders/map/tile_*.png``.
"""

from pathlib import Path


if __name__ == "__main__":
    root = Path(__file__).resolve().parent.parent
    print("Текущий атлас земли — 3D, не векторный.")
    print("Сборка: blender --background --factory-startup --python blender/build_map_3d_assets.py")
    print("Финализация: python blender/finalize_3d_art.py")
    print("Прежний векторный генератор: blender/legacy_generate_terrain_atlas_vector.py")
    print(f"Проект: {root}")
    raise SystemExit(1)
