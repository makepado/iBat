// SPDX-License-Identifier: GPL-3.0-only
// This file is part of iBattery.

import Dispatch
import Foundation

private func runHelperDaemon() -> Never {
    let service = HelperService()
    let listener = NSXPCListener(machServiceName: HelperConstants.machServiceName)
    listener.delegate = service

    // Restore system default charging before exit on termination signals.
    let signalQueue = DispatchQueue(label: "io.github.makepado.iBattery.helper.signals")
    signal(SIGTERM, SIG_IGN)
    signal(SIGINT, SIG_IGN)

    let sigtermSource = DispatchSource.makeSignalSource(signal: SIGTERM, queue: signalQueue)
    sigtermSource.setEventHandler {
        service.restoreDefaultsSync()
        exit(0)
    }
    sigtermSource.resume()

    let sigintSource = DispatchSource.makeSignalSource(signal: SIGINT, queue: signalQueue)
    sigintSource.setEventHandler {
        service.restoreDefaultsSync()
        exit(0)
    }
    sigintSource.resume()

    withExtendedLifetime((sigtermSource, sigintSource)) {
        listener.resume()
        dispatchMain()
    }
}

runHelperDaemon()
