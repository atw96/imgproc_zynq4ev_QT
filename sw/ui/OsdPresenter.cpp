#include "OsdPresenter.h"

#include <QWidget>
#include <QPainter>
#include <cstring>

#ifndef _WIN32
#include <fcntl.h>
#include <unistd.h>
#include <sys/mman.h>
#endif

OsdPresenter::OsdPresenter(QWidget *root, QObject *parent)
	: QObject(parent), m_root(root), m_fd(-1), m_fb(0), m_fbBytes(1920 * 1080 * 4),
	  m_blendArmed(0)
{
	m_img = QImage(1920, 1080, QImage::Format_ARGB32_Premultiplied);
	m_img.fill(Qt::transparent);
}

bool OsdPresenter::openFb(const QString &path)
{
#ifdef _WIN32
	(void)path;
	return false;
#else
	m_fd = open(path.toLocal8Bit().constData(), O_RDWR);
	if (m_fd < 0)
		return false;
	m_fb = (uchar *)mmap(NULL, (size_t)m_fbBytes, PROT_READ | PROT_WRITE, MAP_SHARED, m_fd, 0);
	return m_fb != MAP_FAILED;
#endif
}

void OsdPresenter::markDirty(const QRect &r)
{
	m_dirty.append(r.isValid() ? r : QRect(0, 0, 1920, 1080));
}

void OsdPresenter::blit(const QRect &r)
{
	if (!m_fb)
		return;
	QRect c = r.intersected(QRect(0, 0, 1920, 1080));
	for (int y = c.top(); y <= c.bottom(); y++) {
		const uchar *src = m_img.constScanLine(y) + c.left() * 4;
		uchar *dst = m_fb + (y * 1920 + c.left()) * 4;
		memcpy(dst, src, (size_t)c.width() * 4);
	}
}

void OsdPresenter::renderNow()
{
	QRect dirty = QRect(0, 0, 1920, 1080);
	if (!m_dirty.isEmpty()) {
		dirty = m_dirty.first();
		for (int i = 1; i < m_dirty.size(); i++)
			dirty = dirty.united(m_dirty[i]);
	}
	m_dirty.clear();
	QPainter p(&m_img);
	p.setCompositionMode(QPainter::CompositionMode_Source);
	p.fillRect(dirty, Qt::transparent);
	p.setCompositionMode(QPainter::CompositionMode_SourceOver);
	m_root->render(&p, dirty.topLeft(), QRegion(dirty));
	p.end();
	blit(dirty);
	/* First full transparent frame is in DDR; then turn blend on. */
	if (m_fb && !m_blendArmed)
		enableBlend();
}

void OsdPresenter::enableBlend()
{
#ifdef _WIN32
	m_blendArmed = 1;
#else
	int fd = open("/dev/mem", O_RDWR | O_SYNC);
	if (fd < 0)
		return;
	void *map = mmap(NULL, 4096, PROT_READ | PROT_WRITE, MAP_SHARED, fd, 0xA0090000);
	close(fd);
	if (map == MAP_FAILED)
		return;
	volatile unsigned *reg = (volatile unsigned *)map;
	reg[0] = 1u;
	munmap(map, 4096);
	m_blendArmed = 1;
#endif
}

bool OsdPresenter::savePng(const QString &path) const
{
	return m_img.save(path);
}
