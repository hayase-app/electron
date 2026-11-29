import process from 'node:process'

import { is } from '@electron-toolkit/utils'
import { app, crashReporter } from 'electron'
import log from 'electron-log/main'

// On Windows, the exit code of a crashed process is an NTSTATUS value, for example 0xC0000005 (access violation).
function hex (code: number) {
  return '0x' + (code >>> 0).toString(16).toUpperCase().padStart(8, '0')
}

if (is.dev) {
  // Write minidumps to app.getPath('crashDumps'). Do not upload them.
  crashReporter.start({ uploadToServer: false })

  // Child processes (GPU, renderer, utility) inherit this variable and write Chromium logs to stderr.
  process.env.ELECTRON_ENABLE_LOGGING = '1'

  process.on('uncaughtExceptionMonitor', (error, origin) => {
    log.error('[diagnostics] Main process uncaught exception:', origin, error)
  })

  process.on('unhandledRejection', reason => {
    log.error('[diagnostics] Main process unhandled rejection:', reason)
  })

  app.on('child-process-gone', (_event, details) => {
    log.error('[diagnostics] Child process gone:', { ...details, exitCode: hex(details.exitCode) })
  })

  app.on('render-process-gone', (_event, webContents, details) => {
    log.error('[diagnostics] Render process gone:', webContents.getURL(), { ...details, exitCode: hex(details.exitCode) })
  })

  app.on('web-contents-created', (_event, webContents) => {
    const id = `[diagnostics] [webContents ${webContents.id}]`

    webContents.on('unresponsive', () => log.warn(id, 'Unresponsive:', webContents.getURL()))
    webContents.on('responsive', () => log.warn(id, 'Responsive again:', webContents.getURL()))
    webContents.on('did-fail-load', (_event, errorCode, errorDescription, url, isMainFrame) => {
      log.warn(id, 'Load failed:', { errorCode, errorDescription, url, isMainFrame })
    })
    webContents.on('preload-error', (_event, preloadPath, error) => log.error(id, 'Preload error:', preloadPath, error))
    webContents.on('did-navigate', (_event, url) => log.info(id, 'Navigate:', url))
    webContents.on('did-navigate-in-page', (_event, url, isMainFrame) => {
      if (isMainFrame) log.info(id, 'Navigate in page:', url)
    })
    webContents.on('enter-html-full-screen', () => log.info(id, 'Enter HTML fullscreen'))
    webContents.on('leave-html-full-screen', () => log.info(id, 'Leave HTML fullscreen'))
    webContents.on('media-started-playing', () => log.info(id, 'Media started playing'))
    webContents.on('media-paused', () => log.info(id, 'Media paused'))
    webContents.on('destroyed', () => log.info(id, 'Destroyed'))
  })

  app.on('gpu-info-update', () => log.debug('[diagnostics] GPU info update:', app.getGPUFeatureStatus()))

  app.on('ready', async () => {
    log.info('[diagnostics] Versions:', process.versions)
    log.info('[diagnostics] Command line:', process.argv)
    log.info('[diagnostics] Crash dumps:', app.getPath('crashDumps'))
    log.info('[diagnostics] Log file:', log.transports.file.getFile().path)
    log.info('[diagnostics] GPU feature status:', app.getGPUFeatureStatus())
    try {
      log.info('[diagnostics] GPU info:', JSON.stringify(await app.getGPUInfo('basic')))
    } catch (error) {
      log.warn('[diagnostics] GPU info not available:', error)
    }
  })
}
