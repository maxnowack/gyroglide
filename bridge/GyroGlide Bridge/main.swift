//
//  main.swift
//  Gyroglide Bridge
//
//  Pure AppKit entry point. No SwiftUI.
//

import AppKit

let delegate = AppDelegate()
NSApplication.shared.delegate = delegate
_ = NSApplicationMain(CommandLine.argc, CommandLine.unsafeArgv)
