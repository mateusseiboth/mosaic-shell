// wlr-screencopy for Mosaic: lets screen capture tools (xdg-desktop-portal-wlr
// for screen sharing, grim for screenshots) copy what the shell shows. The
// frame is the window's own rendering (QQuickWindow::grabWindow), written
// into the client's shared-memory buffer.
#pragma once

#include <QtCore/QRect>
#include <QtWaylandCompositor/QWaylandCompositorExtensionTemplate>
#include <QtWaylandCompositor/QWaylandQuickExtension>

#include "qwayland-server-wlr-screencopy-unstable-v1.h"

class QQuickWindow;

class ScreencopyManager : public QWaylandCompositorExtensionTemplate<ScreencopyManager>,
                          public QtWaylandServer::zwlr_screencopy_manager_v1
{
    Q_OBJECT
public:
    ScreencopyManager();
    explicit ScreencopyManager(QWaylandCompositor *compositor);
    void initialize() override;

protected:
    void zwlr_screencopy_manager_v1_capture_output(Resource *resource, uint32_t frame, int32_t overlay_cursor,
                                                    struct ::wl_resource *output) override;
    void zwlr_screencopy_manager_v1_capture_output_region(Resource *resource, uint32_t frame, int32_t overlay_cursor,
                                                           struct ::wl_resource *output, int32_t x, int32_t y,
                                                           int32_t width, int32_t height) override;
    void zwlr_screencopy_manager_v1_destroy(Resource *resource) override;

private:
    void capture(Resource *resource, uint32_t frame, struct ::wl_resource *output, const QRect &logical);
};

Q_COMPOSITOR_DECLARE_QUICK_EXTENSION_CLASS(ScreencopyManager)

// The part of a window's picture (in its pixels) that `logical` (in its
// logical units) covers; the whole picture when `logical` is empty.
QRect screencopyPixelRect(const QRect &logical, const QSize &logicalSize, const QSize &pixelSize);

extern "C" void mosaic_register_screencopy();
