#ifndef OSD_PRESENTER_H
#define OSD_PRESENTER_H

#include <QObject>
#include <QImage>
#include <QRect>
#include <QVector>

class QWidget;

class OsdPresenter : public QObject {
	Q_OBJECT
public:
	explicit OsdPresenter(QWidget *root, QObject *parent = 0);
	bool openFb(const QString &path);
	void markDirty(const QRect &r);
	void renderNow();
	QImage snapshot() const { return m_img; }
	bool savePng(const QString &path) const;

private:
	QWidget *m_root;
	QImage m_img;
	QVector<QRect> m_dirty;
	int m_fd;
	uchar *m_fb;
	int m_fbBytes;
	int m_blendArmed;
	void blit(const QRect &r);
	void enableBlend();
};

#endif
