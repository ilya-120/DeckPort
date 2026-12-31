# DeckPort 1.2 · Windows x64 preview

[Скачать установщик](https://github.com/ilya-120/DeckPort/releases/download/v1.2/DeckPort-1.2-Windows-x64-Setup.exe) · [Руководство](../README.ru.md) · [Build instructions](#build-on-windows)

## Установка

1. Используйте Windows 10 22H2 или Windows 11 для x64. Нужны .NET Framework 4.8 и [Microsoft Edge WebView2 Runtime](https://developer.microsoft.com/microsoft-edge/webview2/). Если при запуске DeckPort не находит WebView2, установите Evergreen Runtime с сайта Microsoft.
2. Закройте DeckPort и другие программы, которые используют пульт. Установщик работает для текущего пользователя и создаёт ярлык в меню «Пуск». Установщик без подписи издателя. Сверьте хеш с [SHA256SUMS.txt](https://github.com/ilya-120/DeckPort/releases/download/v1.2/SHA256SUMS.txt). В PowerShell из папки с загрузкой выполните следующую команду.

```powershell
Get-FileHash .\DeckPort-1.2-Windows-x64-Setup.exe -Algorithm SHA256
```

3. Подключите DDJ-400 к USB. Убавьте MASTER LEVEL и HEADPHONES LEVEL. Колонки подключите к MASTER, наушники к PHONES. Запустите DeckPort.

## Проверка с пультом

| Что проверить | Ожидаемый результат |
| --- | --- |
| Подключение | Вверху горят индикаторы DDJ-400 и MIDI. Внизу видна частота аудиовыхода. При движении фейдера меняется счётчик MIDI. |
| «Проверить звук» | MASTER звучит на RCA. При четырёх каналах вторая кнопка отправляет отдельный сигнал в наушники. Поверните HEADPHONES MIXING в сторону CUE. |
| Локальные файлы | Добавьте два коротких WAV. Выберите первый энкодером BROWSE и нажмите LOAD слева. Загрузите второй справа. PLAY, CUE, темп, EQ и фейдеры должны работать независимо. |
| Вкладки | Запустите плеер, нажмите LOAD A и вернитесь на «Деки». Закреплённая вкладка остаётся активной. Для LOAD B используйте другой сервис. |
| Кроссфейдер | Проверьте левый край, середину и правый край сначала на локальных файлах. Если у веб-плеера указано «Громкость на сайте», проверьте уровень в самом плеере. |
| Повторное подключение | Остановите воспроизведение, переподключите USB и дождитесь появления обоих индикаторов. |

**Если недоступен CUE**, проверьте свойства DDJ-400 в параметрах звука Windows. Выберите четырёхканальную конфигурацию, если драйвер её предлагает, и перезапустите DeckPort. При стереовыходе приложение отключает прослушивание на каналах 3–4. Веб-плееры всегда используют системный выход и не имеют отдельного CUE.

**Если не играет Apple Music**, проверьте вход и подписку на [music.apple.com](https://music.apple.com/) в обычном браузере. Встроенный WebView2 использует собственное хранилище входа. Успешная работа в браузере не гарантирует воспроизведение внутри DeckPort. Кнопка «В браузере» открывает внешний плеер без управления фейдерами DeckPort.

**Если не слышно веб-плеер**, нажмите «Звук Windows» и выберите DDJ-400 в настройках вывода. При необходимости проверьте устройство вывода в системном микшере громкости. После выхода из DeckPort выбранный системный выход сохраняется.

## Удаление и данные

Перед удалением выйдите из аккаунтов на страницах сервисов. Закройте DeckPort и удалите программу через «Параметры» → «Приложения». Файлы программы находятся в `%LOCALAPPDATA%\Programs\DeckPort`. Профиль браузера в `%LOCALAPPDATA%\DeckPort\WebView2` сохраняется при обновлении и удалении. Не прикладывайте его к отчётам об ошибках.

## Build on Windows

Use a current .NET SDK, the .NET Framework 4.8 targeting pack and NSIS 3 with Unicode support. From the project root, run the following in PowerShell.

```powershell
.\Windows\Build.ps1
```

The installer is written to `dist\DeckPort-1.2-Windows-x64-Setup.exe`. Setup uses an explicit file list. Normal operation uses WASAPI shared mode, MIDI via WinMM, local file decoding via NAudio and Windows Media Foundation, and separate WebView2 controls for the interface and websites. Only the local interface has access to native messages.

On a **clean test machine**, run `.\Windows\Test-Installer.ps1` to install, run offline checks and uninstall. This test refuses to overwrite an existing installation. The app's `--self-test` exercises the mixer, WAV decoder and host restrictions. The `--smoke` option creates an isolated temporary WebView2 profile and tests local UI and MIDI commands without hardware or service accounts.
