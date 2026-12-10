# Лаборатория биосинтеза

3D-игра с видом от первого лица на Godot 4.7. Днём выращивайте образцы на заказ, ночью разбирайтесь с тем, что вырвалось.

**Играть в браузере:** https://sanjarrr0011-ui.github.io/biolab-game/ (лучше с компьютера)

Подробно обо всём: `Книга об игре.pdf`.

## Как открыть
1. Скачайте Godot 4.7 (обычную версию, не .NET): https://godotengine.org/download
2. Откройте Godot, нажмите Import и выберите файл `project.godot` из этой папки.
3. Нажмите ▶ справа вверху (на Mac Cmd+B, на Windows F5).

## Где что менять
- `scripts/data.gd`: растения, цены, заказы, записки, улучшения
- `scripts/game.gd`: правила игры
- `scripts/world.gd`: графика, `scripts/sound.gd`: звук, `scripts/main.gd`: меню и управление

Шрифты Manrope и Unbounded, лицензия OFL (папка `fonts`).
