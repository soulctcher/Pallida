// SPDX-License-Identifier: MPL-2.0

// Pallida's AppLoad adapter. Only the short packet and frame relay runs in
// the host environment. The browser and its controller run in the private root.
package main

import (
	"bufio"
	"context"
	"encoding/base64"
	"encoding/binary"
	"encoding/json"
	"errors"
	"fmt"
	"io"
	"net"
	"net/url"
	"os"
	"os/exec"
	"os/signal"
	"path/filepath"
	"runtime"
	"runtime/debug"
	"strings"
	"syscall"
	"time"
)

const base = "/home/root/.local/share/Pallida"

// The only secret this interface accepts is a newly typed value from the
// local editor. The reply structs have no field for a saved password.
type fields struct {
	History   bool   `json:"history,omitempty"`
	Bookmarks bool   `json:"bookmarks,omitempty"`
	Folder    string `json:"folder,omitempty"`
	Tags      string `json:"tags,omitempty"`
	Query     string `json:"query,omitempty"`
	Sort      string `json:"sort,omitempty"`
	Parent    string `json:"parent,omitempty"`
	Match     bool   `json:"match,omitempty"`
	Words     bool   `json:"words,omitempty"`
	Accents   bool   `json:"accents,omitempty"`
	Highlight bool   `json:"highlight,omitempty"`
	Ask       bool   `json:"ask,omitempty"`
	Address   string `json:"address"`
	Name      string `json:"name"`
	Secret    string `json:"secret,omitempty"`
}
type command struct {
	Renderer      string  `json:"renderer,omitempty"`
	Developer     bool    `json:"developer,omitempty"`
	JPEGQuality   int     `json:"jpegQuality,omitempty"`
	RenderPercent int     `json:"renderPercent,omitempty"`
	Serial        int     `json:"serial,omitempty"`
	Full          bool    `json:"full,omitempty"`
	Fields        *fields `json:"fields,omitempty"`
	Op            string  `json:"op"`
	Value         string  `json:"value,omitempty"`
	W             int     `json:"w,omitempty"`
	H             int     `json:"h,omitempty"`
	Scale         float64 `json:"scale,omitempty"`
	X             float64 `json:"x,omitempty"`
	Y             float64 `json:"y,omitempty"`
	DX            float64 `json:"dx,omitempty"`
	Delta         int     `json:"delta,omitempty"`
}
type update struct {
	Scene     *pageScene    `json:"scene,omitempty"`
	Sample    *renderSample `json:"sample,omitempty"`
	captureMS int64
	resume    string
	CanResume bool              `json:"canResume,omitempty"`
	Timing    *pageTiming       `json:"timing,omitempty"`
	Timings   []timingRecord    `json:"timings,omitempty"`
	Revision  int               `json:"revision,omitempty"`
	Loading   bool              `json:"loading,omitempty"`
	Security  string            `json:"security,omitempty"`
	Document  string            `json:"document,omitempty"`
	Identity  *siteIdentity     `json:"identity,omitempty"`
	Zoom      int               `json:"zoom,omitempty"`
	Matches   *matchCount       `json:"matches,omitempty"`
	Context   *pageContext      `json:"context,omitempty"`
	Pan       *panBounds        `json:"pan,omitempty"`
	Copy      string            `json:"copy,omitempty"`
	Download  *record           `json:"download,omitempty"`
	Options   *preferences      `json:"options,omitempty"`
	Panel     *records          `json:"panel,omitempty"`
	TabList   []tabLabel        `json:"tabList,omitempty"`
	Active    string            `json:"active,omitempty"`
	Private   bool              `json:"private,omitempty"`
	Target    string            `json:"target,omitempty"`
	PDF       string            `json:"pdf,omitempty"`
	Title     string            `json:"title,omitempty"`
	Edit      *bookmarkEdit     `json:"edit,omitempty"`
	Settings  *privacy          `json:"settings,omitempty"`
	Passwords *passwordSettings `json:"passwords,omitempty"`
	Info      *appInfo          `json:"info,omitempty"`
	List      *bookmarks        `json:"list,omitempty"`
	Login     *loginPrompt      `json:"login,omitempty"`
	Star      string            `json:"star,omitempty"`
	Near      *bool             `json:"near,omitempty"`
	Frame     string            `json:"frame,omitempty"`
	Image     string            `json:"image,omitempty"`
	Site      string            `json:"site,omitempty"`
	Address   string            `json:"address,omitempty"`
	Editing   bool              `json:"editing,omitempty"`
	Reader    bool              `json:"reader,omitempty"`
	Status    string            `json:"status,omitempty"`
	Error     string            `json:"error,omitempty"`
	Fatal     bool              `json:"fatal,omitempty"`
	Tabs      int               `json:"tabs,omitempty"`

	ReaderPage        int        `json:"readerPage,omitempty"`
	SceneIssue        string     `json:"sceneIssue,omitempty"`
	ImportUnavailable bool       `json:"importUnavailable,omitempty"`
	Library           *tabletAPI `json:"library,omitempty"`
}

func validURL(raw string) bool {
	u, err := url.Parse(raw)
	return err == nil && len(raw) <= 2048 && u.Hostname() != "" && u.Scheme == "https" && u.User == nil && !strings.ContainsAny(raw, "\r\n\t \\")
}
func engineCommand(home string) (*exec.Cmd, error) {
	exe, err := os.Executable()
	if err != nil {
		return nil, err
	}
	if runtime.GOARCH != "arm64" {
		// The desktop harness always uses a disposable profile.
		return exec.Command(exe, "--engine", home), nil
	}
	model, err := os.ReadFile("/sys/firmware/devicetree/base/model")
	if err != nil || !strings.Contains(strings.ToLower(string(model)), "ferrari") {
		return nil, errors.New("unsupported tablet")
	}
	root, err := prepareTablet(exe, base, 65534, 65534)
	if err != nil {
		return nil, err
	}
	args := []string{"--quiet", "--collect", "--wait", "--pipe", "--unit=" + browserUnit,
		"-p", "RootDirectory=" + root,
		"-p", "BindReadOnlyPaths=" + exe + ":/engine",
		"-p", "BindReadOnlyPaths=/etc/resolv.conf:/etc/resolv.conf",
		// Keep the firmware's optional system fonts separate from our fallback
		// families. Skip missing directories and exclude nested mounts.
		"-p", "BindReadOnlyPaths=-/usr/share/fonts:/usr/share/firmware-fonts:norbind",
		"-p", "BindPaths=" + base + "/profile:/profile",
		"-p", "User=nobody", "-p", "NoNewPrivileges=yes", "-p", "PrivateDevices=yes",
		"-p", "PrivateTmp=yes", "-p", "ProtectSystem=strict", "-p", "ReadWritePaths=/profile",
		// Keep a hard ceiling, but let the engine free its caches. Kernel
		// throttling can block the compositor while it holds decoded pages.
		"-p", "MemoryMax=900M",
		"-p", "MountAPIVFS=yes", "-p", "TasksMax=384", "-p", "TimeoutStopSec=6",
		"-E", "HOME=/profile", "-E", "LANG=C", "/engine", "--engine", home}
	return exec.Command("systemd-run", args...), nil
}

func readPacket(c *net.UnixConn) (command, error) {
	var h [8]byte
	for {
		n, err := c.Read(h[:])
		if err != nil {
			return command{}, err
		}
		if n != 8 {
			return command{}, errors.New("invalid packet header")
		}
		kind, size := binary.LittleEndian.Uint32(h[:]), binary.LittleEndian.Uint32(h[4:])
		if kind == 0xffffffff {
			return command{}, io.EOF
		}
		if size > 16384 {
			return command{}, errors.New("oversized control")
		}
		b := make([]byte, size+1)
		if size > 0 {
			if n, err = c.Read(b); err != nil || n != int(size) {
				return command{}, errors.New("incomplete control")
			}
		}
		if kind != 1 {
			continue
		}
		var input command
		if json.Unmarshal(b[:size], &input) != nil {
			continue
		}
		return input, nil
	}
}
func sendPacket(c *net.UnixConn, msg update) error {
	b, err := json.Marshal(msg)
	if err != nil {
		return err
	}
	var h [8]byte
	binary.LittleEndian.PutUint32(h[:], 1)
	binary.LittleEndian.PutUint32(h[4:], uint32(len(b)))
	c.SetWriteDeadline(time.Now().Add(3 * time.Second))
	if _, err = c.Write(h[:]); err == nil {
		_, err = c.Write(b)
	}
	return err
}
func frameFile(dir string, seq int, msg *update) error {
	msg.Image = ""
	if msg.Scene != nil {
		if err := sceneFiles(dir, seq, msg); err != nil {
			return err
		}
	}
	if seq > 3 && (msg.Frame != "" || msg.Scene != nil) {
		os.Remove(filepath.Join(dir, fmt.Sprintf("%d.jpg", seq-3)))
	}
	if msg.Frame == "" {
		return nil
	}
	data, err := base64.StdEncoding.DecodeString(msg.Frame)
	if err != nil {
		return err
	}
	msg.Frame = ""
	name := filepath.Join(dir, fmt.Sprintf("%d.jpg", seq))
	if err = os.WriteFile(name, data, 0600); err != nil {
		return err
	}
	msg.Image = (&url.URL{Scheme: "file", Path: name}).String()
	return nil
}
func (s *session) relay(ctx context.Context, c *net.UnixConn, first command) error {
	dir, err := os.MkdirTemp("", "pallida-")
	if err != nil {
		return err
	}
	defer os.RemoveAll(dir)
	cmd, err := s.launch(s.home)
	if err != nil {
		return err
	}
	in, err := cmd.StdinPipe()
	if err != nil {
		return err
	}
	out, err := cmd.StdoutPipe()
	if err != nil {
		return err
	}
	if err = cmd.Start(); err != nil {
		return err
	}
	defer func() {
		in.Close()
		done := make(chan struct{})
		go func() { cmd.Wait(); close(done) }()
		select {
		case <-done:
		case <-time.After(9 * time.Second):
			cmd.Process.Kill()
			<-done
		}
	}()
	ctx, cancel := context.WithCancel(ctx)
	defer cancel()
	replies := make(chan engineReply)
	go func() {
		defer close(replies)
		scan := bufio.NewScanner(out)
		scan.Buffer(make([]byte, 65536), 96<<20)
		for scan.Scan() {
			var u engineReply
			if json.Unmarshal(scan.Bytes(), &u) != nil {
				return
			}
			select {
			case replies <- u:
			case <-ctx.Done():
				return
			}
		}
	}()
	seq := 0
	var layers [3]int
	tiles := layerStore{dir: dir}
	privateFrames := false
	disk, root := base, libraryRoot
	if runtime.GOARCH != "arm64" {
		disk, root = dir, dir
	}
	options := loadPreferences(disk, s.home)
	first.Developer = options.Developer
	first.Renderer = options.Renderer
	first.JPEGQuality = options.JPEGQuality
	// Start the browser before resolving a custom folder. A large
	// document library should not delay browser initialization.
	if _, err := in.Write(encodeCommand(first)); err != nil {
		return err
	}
	library := tabletBindings(tabletTable, "/etc/os-release")
	if library != nil && options.Folder != "" {
		index, _ := scanLibrary(root, time.Time{})
		options.FolderName = index.folder(options.Folder)
	}
	if err := sendPacket(c, update{Status: "options", Options: &options, ImportUnavailable: library == nil}); err != nil {
		return err
	}
	log := timingLog{dir: disk}
	var pending *pdfImport
	var verify <-chan time.Time
	var printing bool
	var target string
	reject := func(message string) error { return sendPacket(c, update{Error: message}) }
	for {
		select {
		case <-ctx.Done():
			return nil
		case control, ok := <-s.controls:
			if !ok {
				return nil
			}
			switch control.Op {
			case "folders", "saveFolder", "print", "importDownload", "fetchPDF", "importLinkedPDF":
				if library == nil {
					if err := reject("Saving to My files is unavailable. You can still download files."); err != nil {
						return err
					}
					continue
				}
			}
			switch control.Op {
			case "start", "retry", "restartBlank", "setHome", "displayOptions":
				continue
			case "newTab", "privateTab", "normalTab", "switchTab", "nextTab", "closeTab":
				// A crash during a tab change must not reopen the previous tab.
				s.resume = ""
			case "target":
				if control.Value == "new" || control.Value == "private" || control.Value == "duplicate" {
					s.resume = ""
				}
			case "suggest":
				control.Fields = &fields{History: options.SuggestHistory && !privateFrames, Bookmarks: options.SuggestBookmarks}
				if !control.Fields.History && !control.Fields.Bookmarks {
					continue
				}
			case "visit", "search":
				provider := options.Search
				if !options.AddressSearch {
					provider = ""
				}
				address := location(control.Value, provider)
				if control.Op == "search" && strings.TrimSpace(control.Value) != "" {
					address = engines[options.Search] + url.QueryEscape(control.Value)
					if !validURL(address) {
						address = ""
					}
				}
				if address == "" {
					if !options.AddressSearch && control.Op == "visit" {
						if err := reject("Enter an HTTPS address or turn on web search in Settings → Search."); err != nil {
							return err
						}
						continue
					}
					if err := reject("Enter a search or a valid HTTPS address without credentials."); err != nil {
						return err
					}
					continue
				}
				control = command{Op: "go", Value: address}
			case "recordTiming":
				if options.Developer && log.record(control) != nil {
					if err := sendPacket(c, update{Status: "timingError"}); err != nil {
						return err
					}
				}
				continue
			case "timingLog", "clearTimings":
				if !options.Developer {
					if err := reject("Developer mode is off."); err != nil {
						return err
					}
					continue
				}
				if control.Op == "clearTimings" && log.clear() != nil {
					if err := reject("Could not clear the timing log."); err != nil {
						return err
					}
					continue
				}
				if err := sendPacket(c, update{Status: "timingLog", Timings: log.read()}); err != nil {
					return err
				}
				continue
			case "saveSearch", "saveHome", "saveLayout", "setBar", "saveFolder", "setAddressOption", "setDisplay", "setJPEGQuality", "setRenderPercent", "setRenderer":
				next := options
				if options.Developer && control.Op == "setDisplay" && control.Fields != nil &&
					control.Fields.Name == "developer" && control.Value == "off" && log.clear() != nil {
					if err := reject("Could not clear timings. Developer mode is still enabled."); err != nil {
						return err
					}
					continue
				}
				if control.Op == "saveFolder" {
					index, err := scanLibrary(root, time.Time{})
					if err != nil || index.folder(control.Value) == "" {
						if err := reject("Folder is unavailable. Select another folder."); err != nil {
							return err
						}
						continue
					}
					next.FolderName = index.folder(control.Value)
				}
				msg := next.save(disk, control)
				if msg.Error == "" {
					if next.Developer != options.Developer || next.JPEGQuality != options.JPEGQuality || next.Renderer != options.Renderer {
						mode := command{Op: "displayOptions", Developer: next.Developer, JPEGQuality: next.JPEGQuality, Renderer: next.Renderer}
						if _, err := in.Write(encodeCommand(mode)); err != nil {
							return err
						}
					}
					options = next
				}
				if err := sendPacket(c, msg); err != nil {
					return err
				}
				if msg.Error != "" || control.Op != "saveHome" {
					continue
				}
				s.home = options.Home
				control = command{Op: "setHome", Value: options.Home}
			case "folders":
				index, err := scanLibrary(root, time.Time{})
				if err != nil {
					if err := reject("Could not read My files."); err != nil {
						return err
					}
					continue
				}
				if err = sendPacket(c, update{Status: "folders", Panel: index.page(control.Delta)}); err != nil {
					return err
				}
				continue
			case "print", "importDownload", "importLinkedPDF":
				if printing || pending != nil {
					if err := reject("A PDF is already being saved."); err != nil {
						return err
					}
					continue
				}
				index, err := scanLibrary(root, time.Time{})
				var found bool
				folder := options.Folder
				if control.Op == "importLinkedPDF" {
					folder = control.Value
				}
				target, found = index.target(folder)
				if err != nil || !found {
					if err := reject("Choose an available PDF folder in Settings."); err != nil {
						return err
					}
					continue
				}
				if target == "create" && library.Create == "" {
					if err := reject("Choose an existing folder. Pallida cannot create one on this firmware."); err != nil {
						return err
					}
					continue
				}
				printing = true
			case "importStarted", "importFailed":
				if pending == nil {
					continue
				}
				if control.Op == "importFailed" || (target == "create" && !isID(control.Value)) || (target != "create" && target != control.Value) {
					os.Remove(pending.staged)
					pending = nil
					message := "The tablet could not import the PDF. Check the destination folder."
					switch control.Value {
					case "module":
						message = "Document import is unavailable on this firmware."
					case "library":
						message = "My files is not ready. Wait a moment and try again."
					case "folder":
						message = "Could not create Pallida PDFs. Choose another folder."
					}
					if err := reject(message); err != nil {
						return err
					}
					continue
				}
				pending.target = control.Value
				verify = time.After(550 * time.Millisecond)
				continue
			}
			if _, err := in.Write(encodeCommand(control)); err != nil {
				return err
			}
		case <-verify:
			verify = nil
			if pending == nil {
				continue
			}
			if pending.finished(root) {
				os.Remove(pending.staged)
				if err := sendPacket(c, update{Status: "printed", Title: pending.title}); err != nil {
					return err
				}
				pending = nil
			} else if time.Since(pending.since) > 55*time.Second {
				if err := reject("Import is taking longer than expected. Check My files before retrying."); err != nil {
					return err
				}
				pending = nil
			} else {
				verify = time.After(1200 * time.Millisecond)
			}
		case nearby := <-s.pen:
			if sendPacket(c, update{Near: &nearby}) != nil {
				return nil
			}
		case reply, ok := <-replies:
			if !ok || reply.Fatal {
				return errors.New("engine exited")
			}
			if reply.Layer != nil {
				if options.Developer && options.Renderer == "native" {
					tiles.stage(*reply.Layer)
				}
				continue
			}
			msg := reply.update
			if msg.Scene == nil || msg.Frame != "" || !options.Developer || options.Renderer != "native" {
				tiles.discard()
			}
			// Only the host can supply native bindings, options and file URLs.
			msg.Options = nil
			msg.Library = nil
			msg.ImportUnavailable = false
			msg.CanResume = false
			if msg.Status == "importPDF" {
				continue
			}
			if msg.Error != "" {
				printing = false
			}
			if msg.Status == "pdf" && printing {
				printing = false
				pending, msg = stagePDF(dir, msg, target)
				if pending != nil {
					msg.Library = library
				}
				if err := sendPacket(c, msg); err != nil {
					return err
				}
				continue
			}
			msg.PDF = ""
			// A frame can already be in flight when the renderer changes.
			// Never show an old JPEG or native error after switching modes.
			if msg.Status == "page" && (options.Renderer == "native" && msg.Frame != "" ||
				options.Renderer != "native" && (msg.SceneIssue != "" || msg.Scene != nil && msg.Frame == "")) {
				continue
			}
			if msg.Scene != nil && (options.Renderer == "" || !options.Developer) {
				continue
			}
			if msg.Status == "page" {
				if options.Developer {
					log.observe(msg)
				}
				if privateFrames && !msg.Private {
					for i := max(1, seq-2); i <= seq; i++ {
						os.Remove(filepath.Join(dir, fmt.Sprintf("%d.jpg", i)))
					}
				}
				privateFrames = msg.Private
			}
			if msg.Frame != "" || msg.Scene != nil {
				seq++
				removeScene(dir, seq-3, layers[seq%3])
				layers[seq%3] = 0
				if msg.Scene != nil && msg.Frame != "" {
					for _, p := range msg.Scene.Parts {
						if p.Kind == "image" {
							layers[seq%3]++
						}
					}
				}
			}
			if msg.Scene != nil && msg.Frame == "" {
				msg.Image = ""
				if err := tiles.present(&msg); err != nil {
					return err
				}
				tiles.discard()
				if seq > 3 {
					os.Remove(filepath.Join(dir, fmt.Sprintf("%d.jpg", seq-3)))
				}
			} else if err := frameFile(dir, seq, &msg); err != nil {
				return err
			} else if msg.Image != "" || msg.SceneIssue != "" || msg.Private {
				tiles.advance(nil, "")
			}
			if err := sendPacket(c, msg); err != nil {
				return nil
			}
			s.observe(reply)
		}
	}
}

func main() {
	// Leave room for browser surfaces while streaming large JPEG frames.
	debug.SetMemoryLimit(64 << 20)
	ctx, stop := signal.NotifyContext(context.Background(), syscall.SIGTERM, os.Interrupt)
	defer stop()
	if len(os.Args) == 3 && os.Args[1] == "--engine" {
		if os.Getuid() == 0 {
			return
		}
		runEngine(ctx, os.Args[2])
		return
	}
	if len(os.Args) != 2 {
		return
	}
	addr := &net.UnixAddr{Name: os.Args[1], Net: "unixpacket"}
	var c *net.UnixConn
	for i := 0; i < 80; i++ {
		var err error
		c, err = net.DialUnix("unixpacket", nil, addr)
		if err == nil {
			break
		}
		time.Sleep(50 * time.Millisecond)
	}
	if c == nil {
		return
	}
	defer c.Close()
	home := os.Getenv("PALLIDA_HOME")
	if runtime.GOARCH == "arm64" {
		data, _ := os.ReadFile(base + "/home")
		home = strings.TrimSpace(string(data))
	}
	if !validHome(home) {
		home = defaultHome
	}
	serve(ctx, c, home, engineCommand)
}
