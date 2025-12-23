//
//  logging.swift
//  swiftuiTest
//
//  Created by Paweł Czerwiński on 22/12/2025.
//

import os


#if DEBUG
nonisolated private let logger = Logger()
#endif


nonisolated private func prepareMessage(
    functionName: String,
    file: String,
    line: Int,
    message: String,
    parameters: [String: String]
) -> String {
    var message = message
    let values = parameters.sorted { $0.key < $1.key }
    message += "\n" + functionName + " \(file):\(line)"
    for (key, value) in values {
        message += "\n    \(key): \(value)"
    }
    return message
}


nonisolated func diagnosticsBreadcrumb(
    functionName: String = #function,
    file: String = #file,
    line: Int = #line,
    message: String,
    parameters: [String: String] = [:]
) {
    // TODO: Sentry.addBreadcrumb here
    #if DEBUG
    let logMessage = prepareMessage(
        functionName: functionName,
        file: file,
        line: line,
        message: message,
        parameters: parameters
    )
    logger.info("\(logMessage)")
    #endif
}


nonisolated func diagnosticsNonFatalError(
    functionName: String = #function,
    file: String = #file,
    line: Int = #line,
    message: String,
    parameters: [String: String] = [:],
    crashOnDebug: Bool
) {
    // TODO: Sentry.logError (or something like that) here
    #if DEBUG
    let logMessage = prepareMessage(
        functionName: functionName,
        file: file,
        line: line,
        message: message,
        parameters: parameters
    )
    if crashOnDebug {
        fatalError(logMessage)
    } else {
        logger.info("\(logMessage)")
    }
    #endif
}

