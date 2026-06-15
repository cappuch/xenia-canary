/**
 ******************************************************************************
 * Xenia : Xbox 360 Emulator Research Project                                 *
 ******************************************************************************
 * Copyright 2024 Ben Vanik. All rights reserved.                             *
 * Released under the BSD license - see LICENSE in the root for more details. *
 ******************************************************************************
 */

#ifndef XENIA_UI_WINDOW_MAC_H_
#define XENIA_UI_WINDOW_MAC_H_

#include <memory>
#include <string>

#include "xenia/ui/menu_item.h"
#include "xenia/ui/window.h"

// Forward-declare Objective-C types so the header stays valid for pure C++
// translation units.
#ifdef __OBJC__
@class NSWindow;
@class NSView;
@class XeniaMetalView;
@class XeniaWindowDelegate;
#else
typedef struct objc_object NSWindow;
typedef struct objc_object NSView;
typedef struct objc_object XeniaMetalView;
typedef struct objc_object XeniaWindowDelegate;
#endif

namespace xe {
namespace ui {

class CocoaWindow : public Window {
  using super = Window;

 public:
  CocoaWindow(WindowedAppContext& app_context, const std::string_view title,
              uint32_t desired_logical_width, uint32_t desired_logical_height);
  ~CocoaWindow() override;

  NSWindow* ns_window() const { return window_; }
  NSView* ns_view() const { return view_; }

 protected:
  bool OpenImpl() override;
  void RequestCloseImpl() override;

  void ApplyNewFullscreen() override;
  void ApplyNewTitle() override;
  void ApplyNewMainMenu(MenuItem* old_main_menu) override;
  void FocusImpl() override;

  std::unique_ptr<Surface> CreateSurfaceImpl(
      Surface::TypeFlags allowed_types) override;
  void RequestPaintImpl() override;

 private:
  friend class XeniaWindowDelegate;  // so the Obj-C delegate can call On*

  // Called from the Obj-C delegate.
  void HandleClose();
  void HandleResize();
  void HandleFocusGained();
  void HandleFocusLost();
  void HandleKeyDown(unsigned short key_code, unsigned int modifiers,
                     unsigned int characters);
  void HandleKeyUp(unsigned short key_code, unsigned int modifiers);
  void HandleMouseMove(int32_t x, int32_t y);
  void HandleMouseDown(int button, int32_t x, int32_t y);
  void HandleMouseUp(int button, int32_t x, int32_t y);
  void HandleMouseWheel(int32_t x, int32_t y, float delta_x, float delta_y);

  // Translates a macOS virtual key code to xenia VirtualKey.
  static VirtualKey TranslateVirtualKey(unsigned short key_code);

  // Helper: build an NSMenu tree from a MenuItem tree.
  static NSView* BuildNSMenuFromMenuItem(MenuItem* item);

  NSWindow* window_ = nullptr;   // strong (retained)
  XeniaMetalView* view_ = nullptr;    // strong (retained)
  XeniaWindowDelegate* delegate_ = nullptr;  // strong (retained)
};

// macOS MenuItem backed by NSMenuItem / NSMenu.
class CocoaMenuItem : public MenuItem {
 public:
  CocoaMenuItem(Type type, const std::string& text, const std::string& hotkey,
                std::function<void()> callback);
  ~CocoaMenuItem() override;

 protected:
  void OnChildAdded(MenuItem* child_item) override;
  void OnChildRemoved(MenuItem* child_item) override;

 private:
#ifdef __OBJC__
 public:
  // Accessors used by CocoaWindow when building the menu bar.
  id ns_item() const { return ns_item_; }
  id ns_menu() const { return ns_menu_; }

 private:
  id ns_item_ = nil;  // NSMenuItem* (retained)
  id ns_menu_ = nil;  // NSMenu* (retained, the sub-menu attached to ns_item_)
#endif
};

}  // namespace ui
}  // namespace xe

#endif  // XENIA_UI_WINDOW_MAC_H_
