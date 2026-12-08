#include "screencopy.h"

#include <QtCore/QPointer>
#include <QtGui/QImage>
#include <QtQml/qqml.h>
#include <QtQuick/QQuickWindow>
#include <QtWaylandCompositor/QWaylandCompositor>
#include <QtWaylandCompositor/QWaylandOutput>
#include <wayland-server-core.h>
#include <wayland-server-protocol.h>

#include <cstring>
#include <ctime>

namespace {

// One capture: tells the client the buffer to provide, then fills it.
class ScreencopyFrame : public QtWaylandServer::zwlr_screencopy_frame_v1
{
public:
    ScreencopyFrame(struct ::wl_client *client, uint32_t id, int version, QQuickWindow *window, const QRect &pixels)
        : QtWaylandServer::zwlr_screencopy_frame_v1(client, id, version)
        , m_window(window)
        , m_pixels(pixels)
    {
        const uint32_t stride = uint32_t(pixels.width()) * 4;
        send_buffer(WL_SHM_FORMAT_XRGB8888, pixels.width(), pixels.height(), stride);
        if (version >= 3)
            send_buffer_done();
    }

protected:
    void zwlr_screencopy_frame_v1_copy(Resource *resource, struct ::wl_resource *buffer) override
    {
        copy(resource, buffer, false);
    }
    void zwlr_screencopy_frame_v1_copy_with_damage(Resource *resource, struct ::wl_resource *buffer) override
    {
        copy(resource, buffer, true);
    }
    void zwlr_screencopy_frame_v1_destroy(Resource *resource) override { wl_resource_destroy(resource->handle); }
    void zwlr_screencopy_frame_v1_destroy_resource(Resource *) override { delete this; }

private:
    void copy(Resource *resource, struct ::wl_resource *buffer, bool withDamage)
    {
        struct ::wl_shm_buffer *shm = wl_shm_buffer_get(buffer);
        const bool fits = shm && wl_shm_buffer_get_width(shm) == m_pixels.width()
            && wl_shm_buffer_get_height(shm) == m_pixels.height()
            && wl_shm_buffer_get_stride(shm) >= m_pixels.width() * 4
            && (wl_shm_buffer_get_format(shm) == WL_SHM_FORMAT_XRGB8888
                || wl_shm_buffer_get_format(shm) == WL_SHM_FORMAT_ARGB8888);
        if (!fits || !m_window) {
            send_failed(resource->handle);
            return;
        }
        // Little-endian ARGB32 is the byte order of WL_SHM_FORMAT_[AX]RGB8888.
        const QImage picture = m_window->grabWindow().copy(m_pixels).convertToFormat(QImage::Format_RGB32);
        if (picture.size() != m_pixels.size()) {
            send_failed(resource->handle);
            return;
        }
        const int stride = wl_shm_buffer_get_stride(shm);
        wl_shm_buffer_begin_access(shm);
        auto *data = static_cast<uchar *>(wl_shm_buffer_get_data(shm));
        for (int y = 0; y < picture.height(); ++y)
            std::memcpy(data + y * stride, picture.constScanLine(y), size_t(picture.width()) * 4);
        wl_shm_buffer_end_access(shm);

        send_flags(resource->handle, 0);
        if (withDamage)
            send_damage(resource->handle, 0, 0, m_pixels.width(), m_pixels.height());
        timespec now {};
        clock_gettime(CLOCK_MONOTONIC, &now);
        const uint64_t sec = uint64_t(now.tv_sec);
        send_ready(resource->handle, uint32_t(sec >> 32), uint32_t(sec & 0xffffffff), uint32_t(now.tv_nsec));
    }

    QPointer<QQuickWindow> m_window;
    QRect m_pixels;
};

} // namespace

QRect screencopyPixelRect(const QRect &logical, const QSize &logicalSize, const QSize &pixelSize)
{
    const QRect whole(QPoint(0, 0), pixelSize);
    if (logical.isEmpty() || logicalSize.isEmpty())
        return whole;
    const qreal sx = qreal(pixelSize.width()) / logicalSize.width();
    const qreal sy = qreal(pixelSize.height()) / logicalSize.height();
    const QRect scaled(qRound(logical.x() * sx), qRound(logical.y() * sy), qRound(logical.width() * sx),
                       qRound(logical.height() * sy));
    return scaled.intersected(whole);
}

ScreencopyManager::ScreencopyManager() = default;

ScreencopyManager::ScreencopyManager(QWaylandCompositor *compositor)
    : QWaylandCompositorExtensionTemplate<ScreencopyManager>(compositor)
{
}

void ScreencopyManager::initialize()
{
    QWaylandCompositorExtensionTemplate::initialize();
    auto *compositor = static_cast<QWaylandCompositor *>(extensionContainer());
    if (!compositor) {
        qWarning("mosaic-shell: screencopy needs a compositor");
        return;
    }
    init(compositor->display(), 3);
}

void ScreencopyManager::capture(Resource *resource, uint32_t frame, struct ::wl_resource *output,
                                const QRect &logical)
{
    QWaylandOutput *out = QWaylandOutput::fromResource(output);
    auto *window = out ? qobject_cast<QQuickWindow *>(out->window()) : nullptr;
    const QSize logicalSize = window ? window->size() : QSize();
    const QSize pixelSize = logicalSize * (window ? window->devicePixelRatio() : 1.0);
    const QRect pixels = screencopyPixelRect(logical, logicalSize, pixelSize);
    auto *copy = new ScreencopyFrame(resource->client(), frame, wl_resource_get_version(resource->handle), window,
                                     pixels.isEmpty() ? QRect(0, 0, 1, 1) : pixels);
    Q_UNUSED(copy);
}

void ScreencopyManager::zwlr_screencopy_manager_v1_capture_output(Resource *resource, uint32_t frame, int32_t,
                                                                  struct ::wl_resource *output)
{
    capture(resource, frame, output, QRect());
}

void ScreencopyManager::zwlr_screencopy_manager_v1_capture_output_region(Resource *resource, uint32_t frame,
                                                                         int32_t, struct ::wl_resource *output,
                                                                         int32_t x, int32_t y, int32_t width,
                                                                         int32_t height)
{
    capture(resource, frame, output, QRect(x, y, width, height));
}

void ScreencopyManager::zwlr_screencopy_manager_v1_destroy(Resource *resource)
{
    wl_resource_destroy(resource->handle);
}

extern "C" void mosaic_register_screencopy()
{
    qmlRegisterType<ScreencopyManagerQuickExtension>("Mosaic.Screencopy", 1, 0, "ScreencopyManager");
}
