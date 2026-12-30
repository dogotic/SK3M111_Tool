#pragma once

#include <QObject>
#include <QSocketNotifier>
#include <QStringList>
#include <QVariantList>

class SerialHandler : public QObject
{
    Q_OBJECT
    Q_PROPERTY(QStringList availablePorts READ availablePorts NOTIFY availablePortsChanged)
    Q_PROPERTY(QString receivedData READ receivedData NOTIFY receivedDataChanged)
    Q_PROPERTY(bool isActive READ isActive NOTIFY receivedDataChanged)
    Q_PROPERTY(int rangeGate READ rangeGate NOTIFY receivedDataChanged)    // gate# (normal mode), -1 otherwise
    Q_PROPERTY(double distanceM READ distanceM NOTIFY receivedDataChanged) // metres, -1 if no target
    Q_PROPERTY(bool connected READ connected NOTIFY connectedChanged)
    Q_PROPERTY(QString statusMessage READ statusMessage NOTIFY statusMessageChanged)
    Q_PROPERTY(QVariantList gateEnergies READ gateEnergies NOTIFY gateEnergiesChanged)

public:
    explicit SerialHandler(QObject *parent = nullptr);
    ~SerialHandler();

    QStringList availablePorts() const { return m_availablePorts; }
    QString     receivedData()   const { return m_receivedData; }
    bool        isActive()       const { return m_isActive; }
    int         rangeGate()      const { return m_rangeGate; }
    double      distanceM()      const { return m_distanceM; }
    bool        connected()      const { return m_connected; }
    QString     statusMessage()  const { return m_statusMessage; }
    QVariantList gateEnergies()  const { return m_gateEnergies; }

    Q_INVOKABLE void connectToPort(const QString &portName);
    Q_INVOKABLE void disconnectFromPort();
    Q_INVOKABLE void refreshPorts();
    Q_INVOKABLE void sendConfig(int maxRangeGate, int absenceReportDelay);
    // triggerDb100 / holdDb100: lists of 16 integers, each = dB value × 100
    Q_INVOKABLE void sendThresholds(QVariantList triggerDb100, QVariantList holdDb100);
    Q_INVOKABLE void readThresholds(); // reads all 32 threshold params from device
    Q_INVOKABLE void readFirmwareVersion();
    Q_INVOKABLE void setMode(int mode); // 0=Normal, 1=Report, 2=Debug

signals:
    void availablePortsChanged();
    void receivedDataChanged();
    void connectedChanged();
    void statusMessageChanged();
    void gateEnergiesChanged();
    void thresholdsRead(QVariantList trigDb100, QVariantList holdDb100);

private slots:
    void onDataReady();

private:
    void setStatus(const QString &msg);
    void closePort();
    void sendFrame(const QByteArray &payload);
    void processBuffer();
    void parseAsciiLine(const QByteArray &line);
    void parseCommandResponse(const QByteArray &frame);
    void parseReportFrame(const QByteArray &frame);

    // Command mode helpers
    void enterCommandMode();
    void exitCommandMode();
    void writeParam(quint16 id, quint32 val);
    void readParam(quint16 id);

    int              m_fd        = -1;
    QSocketNotifier *m_notifier  = nullptr;
    QStringList      m_availablePorts;
    QString          m_receivedData;
    QString          m_statusMessage;
    QByteArray       m_buffer;
    bool             m_isActive  = false;
    bool             m_connected = false;
    int              m_rangeGate = -1;
    double           m_distanceM = -1.0;
    // threshold read state
    int              m_readThreshCount = -1;   // -1 = idle
    QList<quint32>   m_readThreshBuf;
    // live per-gate energies (Report mode, 16 × uint16, raw square-of-modulus)
    QVariantList     m_gateEnergies;
};
