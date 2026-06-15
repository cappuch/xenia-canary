/**
 ******************************************************************************
 * Xenia : Xbox 360 Emulator Research Project                                 *
 ******************************************************************************
 * Copyright 2024 Ben Vanik. All rights reserved.                             *
 * Released under the BSD license - see LICENSE in the root for more details. *
 ******************************************************************************
 */

#import <Cocoa/Cocoa.h>
#import <QuartzCore/CAMetalLayer.h>

#include "xenia/base/logging.h"
#include "xenia/ui/surface_mac.h"
#include "xenia/ui/virtual_key.h"
#include "xenia/ui/window_mac.h"

// ---------------------------------------------------------------------------
// XeniaMetalView  – NSView subclass backed by CAMetalLayer
// ---------------------------------------------------------------------------
@interface XeniaMetalView : NSView {
}
@end

@implementation XeniaMetalView

+ (Class)layerClass {
  return [CAMetalLayer class];
}

- (CALayer*)makeBackingLayer {
  CAMetalLayer* layer = [CAMetalLayer layer];
  layer.pixelFormat = MTLPixelFormatBGRA8Unorm;
  layer.framebufferOnly = YES;
  return layer;
}

- (BOOL)wantsUpdateLayer {
  return YES;
}

- (BOOL)acceptsFirstResponder {
  return YES;
}

@end

// ---------------------------------------------------------------------------
// XeniaWindowDelegate  – NSWindowDelegate that routes events back to CocoaWindow
// ---------------------------------------------------------------------------
@interface XeniaWindowDelegate : NSObject <NSWindowDelegate> {
  xe::ui::CocoaWindow* window_;
}
- (instancetype)initWithCocoaWindow:(xe::ui::CocoaWindow*)window;
@end

@implementation XeniaWindowDelegate

- (instancetype)initWithCocoaWindow:(xe::ui::CocoaWindow*)window {
  self = [super init];
  if (self) {
    window_ = window;
  }
  return self;
}

- (BOOL)windowShouldClose:(NSWindow*)sender {
  // Let the common Window code decide; it will call RequestCloseImpl if needed.
  window_->HandleClose();
  // Return NO so the platform doesn't destroy the window out from under us;
  // the common code will close / destroy it on its own schedule.
  return NO;
}

- (void)windowDidResize:(NSNotification*)notification {
  window_->HandleResize();
}

- (void)windowDidBecomeKey:(NSNotification*)notification {
  window_->HandleFocusGained();
}

- (void)windowDidResignKey:(NSNotification*)notification {
  window_->HandleFocusLost();
}

@end

// ---------------------------------------------------------------------------
// XeniaEventView  – thin NSView overlay that captures keyboard / mouse events
//   and routes them into the CocoaWindow.  It is the contentView's first
//   responder so the metal view beneath doesn't need to handle events.
// ---------------------------------------------------------------------------
@interface XeniaEventView : NSView {
  xe::ui::CocoaWindow* window_;
}
- (instancetype)initWithFrame:(NSRect)frame cocoaWindow:(xe::ui::CocoaWindow*)w;
@end

@implementation XeniaEventView

- (instancetype)initWithFrame:(NSRect)frame
                  cocoaWindow:(xe::ui::CocoaWindow*)w {
  self = [super initWithFrame:frame];
  if (self) {
    window_ = w;
  }
  return self;
}

- (BOOL)acceptsFirstResponder { return YES; }
- (BOOL)isFlipped { return YES; }  // y=0 at top, matching Xenia convention

// ---- Keyboard ----
- (void)keyDown:(NSEvent*)event {
  window_->HandleKeyDown([event keyCode], [event modifierFlags],
                         [event characters].length > 0
                             ? (unsigned int)[[event characters]
                                   characterAtIndex:0]
                             : 0);
}

- (void)keyUp:(NSEvent*)event {
  window_->HandleKeyUp([event keyCode], [event modifierFlags]);
}

// ---- Mouse ----
static NSPoint ViewPointFromEvent(NSView* view, NSEvent* event) {
  NSPoint pt = [view convertPoint:[event locationInWindow] fromView:nil];
  return pt;
}

- (void)mouseMoved:(NSEvent*)event {
  NSPoint pt = ViewPointFromEvent(self, event);
  window_->HandleMouseMove(static_cast<int32_t>(pt.x),
                           static_cast<int32_t>(pt.y));
}

- (void)mouseDragged:(NSEvent*)event { [self mouseMoved:event]; }
- (void)rightMouseDragged:(NSEvent*)event { [self mouseMoved:event]; }
- (void)otherMouseDragged:(NSEvent*)event { [self mouseMoved:event]; }

- (void)mouseDown:(NSEvent*)event {
  NSPoint pt = ViewPointFromEvent(self, event);
  window_->HandleMouseDown(0, static_cast<int32_t>(pt.x),
                           static_cast<int32_t>(pt.y));
}

- (void)mouseUp:(NSEvent*)event {
  NSPoint pt = ViewPointFromEvent(self, event);
  window_->HandleMouseUp(0, static_cast<int32_t>(pt.x),
                         static_cast<int32_t>(pt.y));
}

- (void)rightMouseDown:(NSEvent*)event {
  NSPoint pt = ViewPointFromEvent(self, event);
  window_->HandleMouseDown(1, static_cast<int32_t>(pt.x),
                           static_cast<int32_t>(pt.y));
}

- (void)rightMouseUp:(NSEvent*)event {
  NSPoint pt = ViewPointFromEvent(self, event);
  window_->HandleMouseUp(1, static_cast<int32_t>(pt.x),
                         static_cast<int32_t>(pt.y));
}

- (void)otherMouseDown:(NSEvent*)event {
  NSPoint pt = ViewPointFromEvent(self, event);
  window_->HandleMouseDown(2, static_cast<int32_t>(pt.x),
                           static_cast<int32_t>(pt.y));
}

- (void)otherMouseUp:(NSEvent*)event {
  NSPoint pt = ViewPointFromEvent(self, event);
  window_->HandleMouseUp(2, static_cast<int32_t>(pt.x),
                         static_cast<int32_t>(pt.y));
}

- (void)scrollWheel:(NSEvent*)event {
  NSPoint pt = ViewPointFromEvent(self, event);
  window_->HandleMouseWheel(
      static_cast<int32_t>(pt.x), static_cast<int32_t>(pt.y),
      static_cast<float>([event scrollingDeltaX]),
      static_cast<float>([event scrollingDeltaY]));
}

@end

namespace xe {
namespace ui {

// ---------------------------------------------------------------------------
// Window::Create factory
// ---------------------------------------------------------------------------
std::unique_ptr<Window> Window::Create(WindowedAppContext& app_context,
                                       const std::string_view title,
                                       uint32_t desired_logical_width,
                                       uint32_t desired_logical_height) {
  return std::make_unique<CocoaWindow>(app_context, title,
                                       desired_logical_width,
                                       desired_logical_height);
}

// ---------------------------------------------------------------------------
// CocoaWindow – constructor / destructor
// ---------------------------------------------------------------------------
CocoaWindow::CocoaWindow(WindowedAppContext& app_context,
                         const std::string_view title,
                         uint32_t desired_logical_width,
                         uint32_t desired_logical_height)
    : Window(app_context, title, desired_logical_width, desired_logical_height) {
}

CocoaWindow::~CocoaWindow() {
  EnterDestructor();
  if (window_) {
    NSWindow* w = window_;
    window_ = nullptr;
    view_ = nullptr;
    [w setDelegate:nil];
    [w close];
  }
  if (delegate_) {
    delegate_ = nullptr;
  }
}

// ---------------------------------------------------------------------------
// OpenImpl
// ---------------------------------------------------------------------------
bool CocoaWindow::OpenImpl() {
  // Ensure NSApplication is initialised (no-op if already done).
  [NSApplication sharedApplication];
  [NSApp setActivationPolicy:NSApplicationActivationPolicyRegular];

  uint32_t w = GetDesiredLogicalWidth();
  uint32_t h = GetDesiredLogicalHeight();
  NSRect content_rect = NSMakeRect(0, 0, CGFloat(w), CGFloat(h));

  NSWindowStyleMask style_mask = NSWindowStyleMaskTitled |
                                 NSWindowStyleMaskClosable |
                                 NSWindowStyleMaskResizable |
                                 NSWindowStyleMaskMiniaturizable;

  NSWindow* ns_window = [[NSWindow alloc]
      initWithContentRect:content_rect
                styleMask:style_mask
                  backing:NSBackingStoreBuffered
                    defer:NO];
  if (!ns_window) {
    XELOGE("CocoaWindow: failed to create NSWindow");
    return false;
  }
  window_ = ns_window;

  // Title
  [ns_window setTitle:[NSString stringWithUTF8String:GetTitle().c_str()]];

  // Create the metal view that fills the entire content area.
  XeniaMetalView* metal_view =
      [[XeniaMetalView alloc] initWithFrame:content_rect];
  metal_view.wantsLayer = YES;
  // makeBackingLayer is invoked automatically when wantsLayer = YES.
  view_ = metal_view;

  // Update the CAMetalLayer's drawable size to match the backing store.
  CGFloat scale = [ns_window backingScaleFactor];
  CAMetalLayer* layer = (CAMetalLayer*)metal_view.layer;
  layer.contentsScale = scale;
  layer.drawableSize =
      CGSizeMake(content_rect.size.width * scale, content_rect.size.height * scale);

  // Add the event-capture overlay as content view (it sits on top).
  XeniaEventView* event_view =
      [[XeniaEventView alloc] initWithFrame:content_rect cocoaWindow:this];
  event_view.autoresizingMask =
      NSViewWidthSizable | NSViewHeightSizable;

  // Metal view behind, event view on top, both fill the window.
  metal_view.autoresizingMask = NSViewWidthSizable | NSViewHeightSizable;
  [ns_window setContentView:metal_view];
  [ns_window.contentView addSubview:event_view];

  [ns_window makeFirstResponder:event_view];
  [ns_window setAcceptsMouseMovedEvents:YES];

  // Delegate
  XeniaWindowDelegate* del =
      [[XeniaWindowDelegate alloc] initWithCocoaWindow:this];
  delegate_ = del;
  [ns_window setDelegate:del];

  // Apply main menu.
  ApplyNewMainMenu(nullptr);

  // Show the window.
  [ns_window center];
  [ns_window makeKeyAndOrderFront:nil];
  [NSApp activateIgnoringOtherApps:YES];

  // Enter fullscreen if requested.
  if (IsFullscreen()) {
    [ns_window toggleFullScreen:nil];
  }

  // Report initial actual size.
  {
    WindowDestructionReceiver destruction_receiver(this);
    CGFloat sc = [ns_window backingScaleFactor];
    NSRect frame = [[ns_window contentView] frame];
    uint32_t phys_w = static_cast<uint32_t>(frame.size.width * sc);
    uint32_t phys_h = static_cast<uint32_t>(frame.size.height * sc);
    OnActualSizeUpdate(phys_w, phys_h, WindowResizeAction::kManual,
                       destruction_receiver);
    if (destruction_receiver.IsWindowDestroyedOrClosed()) {
      return true;
    }
    if ([ns_window isKeyWindow]) {
      OnFocusUpdate(true, destruction_receiver);
      if (destruction_receiver.IsWindowDestroyedOrClosed()) {
        return true;
      }
    }
  }

  return true;
}

// ---------------------------------------------------------------------------
// RequestCloseImpl
// ---------------------------------------------------------------------------
void CocoaWindow::RequestCloseImpl() {
  if (window_) {
    [window_ close];
  }
}

// ---------------------------------------------------------------------------
// ApplyNewFullscreen
// ---------------------------------------------------------------------------
void CocoaWindow::ApplyNewFullscreen() {
  if (!window_) return;
  bool is_fullscreen = ([window_ styleMask] & NSWindowStyleMaskFullScreen) != 0;
  if (IsFullscreen() != is_fullscreen) {
    [window_ toggleFullScreen:nil];
  }
}

// ---------------------------------------------------------------------------
// ApplyNewTitle
// ---------------------------------------------------------------------------
void CocoaWindow::ApplyNewTitle() {
  if (!window_) return;
  [window_ setTitle:[NSString stringWithUTF8String:GetTitle().c_str()]];
}

// ---------------------------------------------------------------------------
// ApplyNewMainMenu
// ---------------------------------------------------------------------------
void CocoaWindow::ApplyNewMainMenu(MenuItem* old_main_menu) {
  MenuItem* main_menu = GetMainMenu();
  if (!main_menu) {
    [NSApp setMainMenu:nil];
    return;
  }

  NSMenu* root_menu = [[NSMenu alloc] initWithTitle:@""];

  // Iterate top-level popup children of the root menu item.
  for (size_t i = 0; i < main_menu->children().size(); ++i) {
    MenuItem* child = main_menu->child(i);
    if (!child) continue;

    NSString* title = [NSString stringWithUTF8String:child->text().c_str()];
    NSMenuItem* top_item = [[NSMenuItem alloc] initWithTitle:title
                                                       action:nil
                                                keyEquivalent:@""];
    NSMenu* submenu = [[NSMenu alloc] initWithTitle:title];
    [top_item setSubmenu:submenu];

    // Add the sub-items.
    for (size_t j = 0; j < child->children().size(); ++j) {
      MenuItem* sub = child->child(j);
      if (!sub) continue;

      if (sub->type() == MenuItem::Type::kSeparator) {
        [submenu addItem:[NSMenuItem separatorItem]];
        continue;
      }

      NSString* sub_title =
          [NSString stringWithUTF8String:sub->text().c_str()];
      NSString* key_equiv = @"";
      if (!sub->hotkey().empty()) {
        // Use last character as the key equivalent (simplified).
        const std::string& hk = sub->hotkey();
        key_equiv = [NSString stringWithUTF8String:hk.c_str()];
      }

      // Use a block-based target/action via NSMenuItem's representedObject +
      // a target object.  The simpler approach: store callback in
      // representedObject via a helper.
      NSMenuItem* sub_item =
          [[NSMenuItem alloc] initWithTitle:sub_title
                                     action:@selector(xeniaMenuAction:)
                              keyEquivalent:key_equiv];
      // Store a pointer to the MenuItem so our action can call OnSelected.
      // We wrap it in an NSValue to avoid Obj-C type-system issues.
      [sub_item setRepresentedObject:[NSValue valueWithPointer:sub]];
      [sub_item setTarget:nil];  // will walk the responder chain

      [submenu addItem:sub_item];
    }

    [root_menu addItem:top_item];
  }

  [NSApp setMainMenu:root_menu];
}

// ---------------------------------------------------------------------------
// FocusImpl
// ---------------------------------------------------------------------------
void CocoaWindow::FocusImpl() {
  if (window_) {
    [window_ makeKeyAndOrderFront:nil];
  }
}

// ---------------------------------------------------------------------------
// CreateSurfaceImpl
// ---------------------------------------------------------------------------
std::unique_ptr<Surface> CocoaWindow::CreateSurfaceImpl(
    Surface::TypeFlags allowed_types) {
  if (!(allowed_types & Surface::kTypeFlag_CAMetalLayer)) {
    return nullptr;
  }
  if (!view_) {
    return nullptr;
  }
  CAMetalLayer* layer = (CAMetalLayer*)((XeniaMetalView*)view_).layer;
  if (!layer) {
    return nullptr;
  }
  return std::make_unique<CAMetalLayerSurface>(layer);
}

// ---------------------------------------------------------------------------
// RequestPaintImpl
// ---------------------------------------------------------------------------
void CocoaWindow::RequestPaintImpl() {
  if (view_) {
    [view_ setNeedsDisplay:YES];
  }
}

// ---------------------------------------------------------------------------
// Event callbacks called from Obj-C delegate/view
// ---------------------------------------------------------------------------
void CocoaWindow::HandleClose() {
  WindowDestructionReceiver destruction_receiver(this);
  OnBeforeClose(destruction_receiver);
  if (destruction_receiver.IsWindowDestroyed()) {
    return;
  }
  // Detach native resources.
  NSWindow* w = window_;
  window_ = nullptr;
  view_ = nullptr;
  [w setDelegate:nil];
  delegate_ = nullptr;

  OnAfterClose();
}

void CocoaWindow::HandleResize() {
  if (!window_ || !view_) return;
  // Update the CAMetalLayer's drawable size.
  CGFloat scale = [window_ backingScaleFactor];
  NSRect frame = [view_ frame];
  CAMetalLayer* layer = (CAMetalLayer*)((XeniaMetalView*)view_).layer;
  if (layer) {
    layer.drawableSize =
        CGSizeMake(frame.size.width * scale, frame.size.height * scale);
  }

  WindowDestructionReceiver destruction_receiver(this);
  uint32_t phys_w = static_cast<uint32_t>(frame.size.width * scale);
  uint32_t phys_h = static_cast<uint32_t>(frame.size.height * scale);
  OnActualSizeUpdate(phys_w, phys_h, WindowResizeAction::kManual,
                     destruction_receiver);
}

void CocoaWindow::HandleFocusGained() {
  WindowDestructionReceiver destruction_receiver(this);
  OnFocusUpdate(true, destruction_receiver);
}

void CocoaWindow::HandleFocusLost() {
  WindowDestructionReceiver destruction_receiver(this);
  OnFocusUpdate(false, destruction_receiver);
}

void CocoaWindow::HandleKeyDown(unsigned short key_code,
                                unsigned int modifiers,
                                unsigned int characters) {
  VirtualKey vk = TranslateVirtualKey(key_code);
  bool shift = (modifiers & NSEventModifierFlagShift) != 0;
  bool ctrl = (modifiers & NSEventModifierFlagControl) != 0;
  bool alt = (modifiers & NSEventModifierFlagOption) != 0;
  bool super_key = (modifiers & NSEventModifierFlagCommand) != 0;
  WindowDestructionReceiver destruction_receiver(this);
  KeyEvent key_event(nullptr, vk, 1, false, shift, ctrl, alt, super_key);
  OnKeyDown(key_event, destruction_receiver);
  if (destruction_receiver.IsWindowDestroyed()) return;
  if (characters >= 0x20 && characters != 0x7F) {
    KeyEvent char_event(nullptr, VirtualKey(characters), 1, false, shift, ctrl,
                        alt, super_key);
    OnKeyChar(char_event, destruction_receiver);
  }
}

void CocoaWindow::HandleKeyUp(unsigned short key_code,
                               unsigned int modifiers) {
  VirtualKey vk = TranslateVirtualKey(key_code);
  bool shift = (modifiers & NSEventModifierFlagShift) != 0;
  bool ctrl = (modifiers & NSEventModifierFlagControl) != 0;
  bool alt = (modifiers & NSEventModifierFlagOption) != 0;
  bool super_key = (modifiers & NSEventModifierFlagCommand) != 0;
  WindowDestructionReceiver destruction_receiver(this);
  KeyEvent key_event(nullptr, vk, 1, true, shift, ctrl, alt, super_key);
  OnKeyUp(key_event, destruction_receiver);
}

void CocoaWindow::HandleMouseMove(int32_t x, int32_t y) {
  WindowDestructionReceiver destruction_receiver(this);
  MouseEvent e(nullptr, MouseEvent::Button::kNone, x, y);
  OnMouseMove(e, destruction_receiver);
}

void CocoaWindow::HandleMouseDown(int button, int32_t x, int32_t y) {
  MouseEvent::Button btn = MouseEvent::Button::kNone;
  switch (button) {
    case 0: btn = MouseEvent::Button::kLeft; break;
    case 1: btn = MouseEvent::Button::kRight; break;
    case 2: btn = MouseEvent::Button::kMiddle; break;
    default: btn = MouseEvent::Button::kNone; break;
  }
  WindowDestructionReceiver destruction_receiver(this);
  MouseEvent e(nullptr, btn, x, y);
  OnMouseDown(e, destruction_receiver);
}

void CocoaWindow::HandleMouseUp(int button, int32_t x, int32_t y) {
  MouseEvent::Button btn = MouseEvent::Button::kNone;
  switch (button) {
    case 0: btn = MouseEvent::Button::kLeft; break;
    case 1: btn = MouseEvent::Button::kRight; break;
    case 2: btn = MouseEvent::Button::kMiddle; break;
    default: btn = MouseEvent::Button::kNone; break;
  }
  WindowDestructionReceiver destruction_receiver(this);
  MouseEvent e(nullptr, btn, x, y);
  OnMouseUp(e, destruction_receiver);
}

void CocoaWindow::HandleMouseWheel(int32_t x, int32_t y, float delta_x,
                                    float delta_y) {
  WindowDestructionReceiver destruction_receiver(this);
  // Xenia's scroll_y: positive = away from user (up), negative = toward user.
  // NSEvent scrollingDeltaY: positive = scroll up (content moves up).
  int32_t scroll_y =
      static_cast<int32_t>(delta_y * MouseEvent::kScrollPerDetent);
  int32_t scroll_x =
      static_cast<int32_t>(delta_x * MouseEvent::kScrollPerDetent);
  MouseEvent e(nullptr, MouseEvent::Button::kNone, x, y, scroll_x, scroll_y);
  OnMouseWheel(e, destruction_receiver);
}

// ---------------------------------------------------------------------------
// TranslateVirtualKey – maps macOS key codes to xenia VirtualKey
// macOS key codes are hardware scan codes (kVK_* in Carbon/HIToolbox).
// ---------------------------------------------------------------------------
VirtualKey CocoaWindow::TranslateVirtualKey(unsigned short key_code) {
  // Common macOS key codes (from HIToolbox/Events.h).
  switch (key_code) {
    case 0x00: return VirtualKey::kA;
    case 0x01: return VirtualKey::kS;
    case 0x02: return VirtualKey::kD;
    case 0x03: return VirtualKey::kF;
    case 0x04: return VirtualKey::kH;
    case 0x05: return VirtualKey::kG;
    case 0x06: return VirtualKey::kZ;
    case 0x07: return VirtualKey::kX;
    case 0x08: return VirtualKey::kC;
    case 0x09: return VirtualKey::kV;
    case 0x0B: return VirtualKey::kB;
    case 0x0C: return VirtualKey::kQ;
    case 0x0D: return VirtualKey::kW;
    case 0x0E: return VirtualKey::kE;
    case 0x0F: return VirtualKey::kR;
    case 0x10: return VirtualKey::kY;
    case 0x11: return VirtualKey::kT;
    case 0x12: return VirtualKey::k1;
    case 0x13: return VirtualKey::k2;
    case 0x14: return VirtualKey::k3;
    case 0x15: return VirtualKey::k4;
    case 0x16: return VirtualKey::k6;
    case 0x17: return VirtualKey::k5;
    case 0x19: return VirtualKey::k9;
    case 0x1A: return VirtualKey::k7;
    case 0x1C: return VirtualKey::k8;
    case 0x1D: return VirtualKey::k0;
    case 0x1F: return VirtualKey::kO;
    case 0x20: return VirtualKey::kU;
    case 0x22: return VirtualKey::kI;
    case 0x23: return VirtualKey::kP;
    case 0x24: return VirtualKey::kReturn;
    case 0x25: return VirtualKey::kL;
    case 0x26: return VirtualKey::kJ;
    case 0x28: return VirtualKey::kK;
    case 0x2C: return VirtualKey::kOem2;  // '/' key
    case 0x2D: return VirtualKey::kN;
    case 0x2E: return VirtualKey::kM;
    case 0x30: return VirtualKey::kTab;
    case 0x31: return VirtualKey::kSpace;
    case 0x33: return VirtualKey::kBack;
    case 0x35: return VirtualKey::kEscape;
    case 0x37: return VirtualKey::kLWin;   // Command
    case 0x38: return VirtualKey::kShift;
    case 0x39: return VirtualKey::kCapital;
    case 0x3A: return VirtualKey::kMenu;   // Option/Alt
    case 0x3B: return VirtualKey::kControl;
    case 0x3C: return VirtualKey::kShift;  // Right Shift
    case 0x3D: return VirtualKey::kMenu;   // Right Option
    case 0x3E: return VirtualKey::kControl;// Right Ctrl
    case 0x3F: return VirtualKey::kNone;   // fn key
    case 0x60: return VirtualKey::kF5;
    case 0x61: return VirtualKey::kF6;
    case 0x62: return VirtualKey::kF7;
    case 0x63: return VirtualKey::kF3;
    case 0x64: return VirtualKey::kF8;
    case 0x65: return VirtualKey::kF9;
    case 0x67: return VirtualKey::kF11;
    case 0x69: return VirtualKey::kF13;
    case 0x6B: return VirtualKey::kF14;
    case 0x6D: return VirtualKey::kF10;
    case 0x6F: return VirtualKey::kF12;
    case 0x71: return VirtualKey::kF15;
    case 0x72: return VirtualKey::kInsert;
    case 0x73: return VirtualKey::kHome;
    case 0x74: return VirtualKey::kPrior;  // Page Up
    case 0x75: return VirtualKey::kDelete;
    case 0x76: return VirtualKey::kF4;
    case 0x77: return VirtualKey::kEnd;
    case 0x78: return VirtualKey::kF2;
    case 0x79: return VirtualKey::kNext;   // Page Down
    case 0x7A: return VirtualKey::kF1;
    case 0x7B: return VirtualKey::kLeft;
    case 0x7C: return VirtualKey::kRight;
    case 0x7D: return VirtualKey::kDown;
    case 0x7E: return VirtualKey::kUp;
    // Numpad
    case 0x52: return VirtualKey::kNumpad0;
    case 0x53: return VirtualKey::kNumpad1;
    case 0x54: return VirtualKey::kNumpad2;
    case 0x55: return VirtualKey::kNumpad3;
    case 0x56: return VirtualKey::kNumpad4;
    case 0x57: return VirtualKey::kNumpad5;
    case 0x58: return VirtualKey::kNumpad6;
    case 0x59: return VirtualKey::kNumpad7;
    case 0x5B: return VirtualKey::kNumpad8;
    case 0x5C: return VirtualKey::kNumpad9;
    case 0x43: return VirtualKey::kMultiply;
    case 0x45: return VirtualKey::kAdd;
    case 0x4E: return VirtualKey::kSubtract;
    case 0x41: return VirtualKey::kDecimal;
    case 0x4B: return VirtualKey::kDivide;
    case 0x4C: return VirtualKey::kReturn;  // Numpad Enter
    default:   return VirtualKey::kNone;
  }
}

// ---------------------------------------------------------------------------
// CocoaMenuItem
// ---------------------------------------------------------------------------
CocoaMenuItem::CocoaMenuItem(Type type, const std::string& text,
                              const std::string& hotkey,
                              std::function<void()> callback)
    : MenuItem(type, text, hotkey, std::move(callback)) {}

CocoaMenuItem::~CocoaMenuItem() = default;

void CocoaMenuItem::OnChildAdded(MenuItem* child_item) {}
void CocoaMenuItem::OnChildRemoved(MenuItem* child_item) {}

// MenuItem factory – the 4-argument form is defined per-platform.
std::unique_ptr<MenuItem> MenuItem::Create(Type type, const std::string& text,
                                           const std::string& hotkey,
                                           std::function<void()> callback) {
  return std::make_unique<CocoaMenuItem>(type, text, hotkey,
                                         std::move(callback));
}

}  // namespace ui
}  // namespace xe
