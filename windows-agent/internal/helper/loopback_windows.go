//go:build windows

package helper

import (
	"context"
	"errors"
	"fmt"
	"runtime"
	"syscall"
	"time"
	"unsafe"

	"golang.org/x/sys/windows"

	"remotecontrol/windows-agent/internal/lang"
)

var (
	iidIAudioClient        = mustGUID("{1CB9AD4C-DBFA-4C32-B178-C2F568A703B2}")
	iidIAudioCaptureClient = mustGUID("{C8ADBD64-E71E-48A0-A4DE-185C395CD317}")
	procCoTaskMemFree      = windows.NewLazySystemDLL("ole32.dll").NewProc("CoTaskMemFree")
)

const (
	deviceGetID = 5

	clientInitialize = 3
	clientStart      = 10
	clientStop       = 11
	clientGetService = 14

	captureGetBuffer     = 3
	captureReleaseBuffer = 4
	captureNextPacket    = 5

	streamLoopback       = 0x00020000
	streamAutoConvert    = 0x80000000
	streamDefaultQuality = 0x08000000
	bufferSilent         = 0x2

	// loopbackPoll, paketlerin okunma aralığıdır; paylaşımlı kip 10 ms'lik paket üretir.
	loopbackPoll = 10 * time.Millisecond
	// deviceCheck, varsayılan çıkışın değişip değişmediğine bakma aralığıdır.
	deviceCheck = 2 * time.Second
)

// waveFormat, WAVEFORMATEX'tir (18 bayt; sıkı dizilim, alanlar doğal hizada).
type waveFormat struct {
	tag, channels     uint16
	rate, bytesPerSec uint32
	align, bits, size uint16
}

var errDeviceChanged = errors.New("helper: varsayılan ses çıkışı değişti")

// CaptureLoopback varsayılan çıkışta çalan sesi WASAPI geri döngüsüyle yakalar. Çıkış aygıtı
// değişirse ya da kaldırılırsa yenisinden sürer.
func CaptureLoopback(ctx context.Context, emit func([]byte)) error {
	runtime.LockOSThread()
	defer runtime.UnlockOSThread()
	if err := windows.CoInitializeEx(0, windows.COINIT_MULTITHREADED); err == nil {
		defer windows.CoUninitialize()
	}
	failed := 0
	for ctx.Err() == nil {
		began := time.Now()
		err := captureDevice(ctx, emit)
		if ctx.Err() != nil || errors.Is(err, errDeviceChanged) {
			continue
		}
		if time.Since(began) > 10*time.Second {
			failed = 0
		}
		// Aygıt takılıp çıkarılırken kısa süre hiç çıkış olmayabilir.
		if failed++; failed > 5 {
			return err
		}
		select {
		case <-ctx.Done():
		case <-time.After(500 * time.Millisecond):
		}
	}
	return ctx.Err()
}

func defaultRender(enum *comObj) (*comObj, string, error) {
	var dev *comObj
	if err := enum.call(enumGetDefaultAudioEndpoint, eRender, eConsole, uintptr(unsafe.Pointer(&dev))); err != nil {
		return nil, "", fmt.Errorf("GetDefaultAudioEndpoint: %w", err)
	}
	var id *uint16
	if err := dev.call(deviceGetID, uintptr(unsafe.Pointer(&id))); err != nil {
		dev.release()
		return nil, "", fmt.Errorf("GetId: %w", err)
	}
	s := windows.UTF16PtrToString(id)
	procCoTaskMemFree.Call(uintptr(unsafe.Pointer(id)))
	return dev, s, nil
}

func captureDevice(ctx context.Context, emit func([]byte)) error {
	var enum, client, capture *comObj
	r, _, _ := procCoCreateInstance.Call(uintptr(unsafe.Pointer(&clsidMMDeviceEnumerator)), 0, clsctxAll,
		uintptr(unsafe.Pointer(&iidIMMDeviceEnumerator)), uintptr(unsafe.Pointer(&enum)))
	if int32(r) < 0 {
		return fmt.Errorf("CoCreateInstance: HRESULT %#x", uint32(r))
	}
	defer enum.release()
	dev, id, err := defaultRender(enum)
	if err != nil {
		return err
	}
	defer dev.release()
	if err := dev.call(deviceActivate, uintptr(unsafe.Pointer(&iidIAudioClient)), clsctxAll, 0, uintptr(unsafe.Pointer(&client))); err != nil {
		return fmt.Errorf("Activate: %w", err)
	}
	defer client.release()
	wf := waveFormat{tag: 1, channels: 2, rate: AudioRate, bytesPerSec: AudioRate * AudioFrameBytes, align: AudioFrameBytes, bits: 16}
	const bufferDuration = 2_000_000 // 200 ms (100 ns birimi)
	if err := client.call(clientInitialize, 0, streamLoopback|streamAutoConvert|streamDefaultQuality,
		bufferDuration, 0, uintptr(unsafe.Pointer(&wf)), 0); err != nil {
		return fmt.Errorf("Initialize: %w", err)
	}
	if err := client.call(clientGetService, uintptr(unsafe.Pointer(&iidIAudioCaptureClient)), uintptr(unsafe.Pointer(&capture))); err != nil {
		return fmt.Errorf("GetService: %w", err)
	}
	defer capture.release()
	if err := client.call(clientStart); err != nil {
		return fmt.Errorf("Start: %w", err)
	}
	defer client.call(clientStop)

	poll := time.NewTicker(loopbackPoll)
	defer poll.Stop()
	checked := time.Now()
	for {
		select {
		case <-ctx.Done():
			return ctx.Err()
		case <-poll.C:
		}
		if time.Since(checked) >= deviceCheck {
			checked = time.Now()
			if d, now, err := defaultRender(enum); err == nil {
				d.release()
				if now != id {
					return errDeviceChanged
				}
			}
		}
		if err := drainPackets(capture, emit); err != nil {
			return err
		}
	}
}

func drainPackets(capture *comObj, emit func([]byte)) error {
	for {
		var frames, flags uint32
		if err := capture.call(captureNextPacket, uintptr(unsafe.Pointer(&frames))); err != nil {
			return fmt.Errorf("GetNextPacketSize: %w", err)
		}
		if frames == 0 {
			return nil
		}
		var data *byte
		if err := capture.call(captureGetBuffer, uintptr(unsafe.Pointer(&data)), uintptr(unsafe.Pointer(&frames)),
			uintptr(unsafe.Pointer(&flags)), 0, 0); err != nil {
			return fmt.Errorf("GetBuffer: %w", err)
		}
		pcm := make([]byte, int(frames)*AudioFrameBytes)
		if flags&bufferSilent == 0 && data != nil {
			copy(pcm, unsafe.Slice(data, len(pcm)))
		}
		syscall.SyscallN(capture.vtbl[captureReleaseBuffer], uintptr(unsafe.Pointer(capture)), uintptr(frames))
		if len(pcm) > 0 {
			emit(pcm)
		}
	}
}

// ConfirmAudio, PC ekranında dinleme izni sorar; varsayılan düğme Hayır.
func (o *WindowsOps) ConfirmAudio(viewer string, timeout time.Duration) (bool, bool, error) {
	if viewer == "" {
		viewer = lang.T("Bağlı kumanda", "A connected controller")
	}
	return askYesNo(lang.T("Remote Control — bilgisayarın sesi", "Remote Control — computer sound"), viewer+lang.T(
		" bu bilgisayarda çalan sesi dinlemek istiyor.\n\n"+
			"İzin verirseniz bilgisayarda çalan her şey (müzik, görüşme, bildirim sesleri) o cihazda duyulur. "+
			"Mikrofon dinlenmez.\n\nİzin veriyor musunuz?",
		" wants to listen to the sound playing on this computer.\n\n"+
			"If you allow it, everything playing on the computer (music, calls, notification sounds) is heard on that device. "+
			"The microphone isn't listened to.\n\nDo you allow it?"), timeout)
}
