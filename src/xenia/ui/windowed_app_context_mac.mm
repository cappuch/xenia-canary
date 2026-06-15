/**
 ******************************************************************************
 * Xenia : Xbox 360 Emulator Research Project                                 *
 ******************************************************************************
 * Copyright 2024 Ben Vanik. All rights reserved.                             *
 * Released under the BSD license - see LICENSE in the root for more details. *
 ******************************************************************************
 */

#import <Cocoa/Cocoa.h>

#include "xenia/ui/windowed_app_context_mac.h"

namespace xe {
namespace ui {

CocoaWindowedAppContext::~CocoaWindowedAppContext() {
  // Execute any remaining pending functions so that fences awaited by
  // CallInUIThreadSynchronous callers are released before the context dies.
  ExecutePendingFunctionsFromUIThread();
}

void CocoaWindowedAppContext::NotifyUILoopOfPendingFunctions() {
  // Dispatch onto the main queue so that ExecutePendingFunctionsFromUIThread
  // is invoked on the UI thread at the next opportunity.  We capture a plain
  // pointer here; the context owns itself and will outlive pending dispatches
  // as long as callers honour the contract documented in windowed_app_context.h.
  CocoaWindowedAppContext* ctx = this;
  dispatch_async(dispatch_get_main_queue(), ^{
    ctx->ExecutePendingFunctionsFromUIThread();
  });
}

void CocoaWindowedAppContext::PlatformQuitFromUIThread() {
  quit_requested_ = true;
  [NSApp terminate:nil];
}

void CocoaWindowedAppContext::RunMainLoop() {
  if (HasQuitFromUIThread()) {
    return;
  }
  // NSApp run does not return until [NSApp terminate] is called (which happens
  // via PlatformQuitFromUIThread → [NSApp terminate:nil]).
  [NSApp run];
  // If the loop exits for any reason other than our own quit, notify the
  // common context so no further pending functions are queued.
  if (!HasQuitFromUIThread()) {
    QuitFromUIThread();
  }
}

}  // namespace ui
}  // namespace xe
