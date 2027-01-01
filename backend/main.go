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
	captureMS int64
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
	args := []string{"--quiet", "--collect", "--wait", "--pipe", "--unit=pallida-browser",
		"-p", "RootDirectory=" + root,
		"-p", "BindReadOnlyPaths=" + exe + ":/engine",
		"-p", "BindReadOnlyPaths=/etc/resolv.conf:/etc/resolv.conf",
		// Keep the firmware's optional system fonts separate from our fallback
		// families. Skip missing directories and exclude nested mounts.
		"-p", "BindReadOnlyPaths=-/usr/share/fonts:/usr/share/firmware-fonts:norbind",
		"-p", "BindPaths=" + base + "/profile:/profile",
		"-p", "User=nobody", "-p", "NoNewPrivileges=yes", "-p", "PrivateDevices=yes",
		"-p", "PrivateTmp=yes", "-p", "ProtectSystem=strict", "-p", "ReadWritePaths=/profile",
		"-p", "MountAPIVFS=yes", "-p", "MemoryMax=900M", "-p", "TasksMax=384", "-p", "TimeoutStopSec=6",
		"-E", "HOME=/profile", "-E", "LANG=C", "/engine", "--engine", home}
	return exec.Command("systemd-run", args...), nil
}

func readPacket(c *net.UnixConn) ([]byte, error) {
	var h [8]byte
	for {
		n, err := c.Read(h[:])
		if err != nil {
			return nil, err
		}
		if n != 8 {
			return nil, errors.New("invalid packet header")
		}
		kind, size := binary.LittleEndian.Uint32(h[:]), binary.LittleEndian.Uint32(h[4:])
		if kind == 0xffffffff {
			return nil, io.EOF
		}
		if size > 16384 {
			return nil, errors.New("oversized control")
		}
		b := make([]byte, size+1)
		if size > 0 {
			if n, err = c.Read(b); err != nil || n != int(size) {
				return nil, errors.New("incomplete control")
			}
		}
		if kind != 1 {
			continue
		}
		var input command
		if json.Unmarshal(b[:size], &input) != nil {
			continue
		}
		return json.Marshal(input)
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
	if seq > 3 {
		os.Remove(filepath.Join(dir, fmt.Sprintf("%d.jpg", seq-3)))
	}
	return nil
}
func relay(ctx context.Context, c *net.UnixConn, home string) error {
	dir, err := os.MkdirTemp("", "pallida-")
	if err != nil {
		return err
	}
	defer os.RemoveAll(dir)
	cmd, err := engineCommand(home)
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
	controls := make(chan []byte, 8)
	ctx, cancel := context.WithCancel(ctx)
	// The startup error path waits on this socket after relay returns.
	// Retire the packet reader first so two routines cannot split a packet.
	readingDone := make(chan struct{})
	defer func() {
		cancel()
		c.SetReadDeadline(time.Now())
		<-readingDone
		c.SetReadDeadline(time.Time{})
	}()
	go func() {
		defer close(readingDone)
		defer close(controls)
		for {
			b, err := readPacket(c)
			if err != nil {
				return
			}
			select {
			case controls <- b:
			case <-ctx.Done():
				return
			}
		}
	}()
	replies := make(chan update)
	go func() {
		defer close(replies)
		scan := bufio.NewScanner(out)
		scan.Buffer(make([]byte, 65536), 96<<20)
		for scan.Scan() {
			var u update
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
	pen := make(chan bool, 2)
	if runtime.GOARCH == "arm64" {
		go proximity(ctx, pen)
	}
	seq := 0
	privateFrames := false
	disk, root := base, libraryRoot
	if runtime.GOARCH != "arm64" {
		disk, root = dir, dir
	}
	options := loadPreferences(disk, home)
	log := timingLog{dir: disk}
	var pending *pdfImport
	var verify <-chan time.Time
	var printing bool
	var target string
	reject := func(message string) error { return sendPacket(c, update{Error: message}) }
	started := false
	for {
		select {
		case <-ctx.Done():
			return nil
		case packet, ok := <-controls:
			if !ok {
				return nil
			}
			var control command
			if json.Unmarshal(packet, &control) != nil {
				continue
			}
			switch control.Op {
			case "start":
				if started {
					continue
				}
				started = true
				control.Developer = options.Developer
				control.JPEGQuality = options.JPEGQuality
				packet, _ = json.Marshal(control)
				// Start the browser before resolving a custom folder. A large
				// document library should not delay browser initialization.
				if _, err := in.Write(append(packet, '\n')); err != nil {
					return err
				}
				if options.Folder != "" {
					index, _ := scanLibrary(root, time.Time{})
					options.FolderName = index.folder(options.Folder)
				}
				if err := sendPacket(c, update{Status: "options", Options: &options}); err != nil {
					return err
				}
				continue
			case "setHome", "displayOptions":
				continue
			case "suggest":
				control.Fields = &fields{History: options.SuggestHistory && !privateFrames, Bookmarks: options.SuggestBookmarks}
				if !control.Fields.History && !control.Fields.Bookmarks {
					continue
				}
				packet, _ = json.Marshal(control)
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
				packet, _ = json.Marshal(command{Op: "go", Value: address})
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
			case "saveSearch", "saveHome", "saveLayout", "setBar", "saveFolder", "setAddressOption", "setDisplay", "setJPEGQuality", "setRenderPercent":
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
					if next.Developer != options.Developer || next.JPEGQuality != options.JPEGQuality {
						mode, _ := json.Marshal(command{Op: "displayOptions", Developer: next.Developer, JPEGQuality: next.JPEGQuality})
						if _, err := in.Write(append(mode, '\n')); err != nil {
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
				packet, _ = json.Marshal(command{Op: "setHome", Value: options.Home})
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
			if _, err := in.Write(append(packet, '\n')); err != nil {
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
		case nearby := <-pen:
			if sendPacket(c, update{Near: &nearby}) != nil {
				return nil
			}
		case msg, ok := <-replies:
			if !ok {
				return errors.New("engine exited")
			}
			// Only host-generated options and file URLs may reach AppLoad.
			msg.Options = nil
			if msg.Status == "importPDF" {
				continue
			}
			if msg.Error != "" {
				printing = false
			}
			if msg.Status == "pdf" && printing {
				printing = false
				pending, msg = stagePDF(dir, msg, target)
				if err := sendPacket(c, msg); err != nil {
					return err
				}
				continue
			}
			msg.PDF = ""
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
			if msg.Frame != "" {
				seq++
			}
			if err := frameFile(dir, seq, &msg); err != nil {
				return err
			}
			if err := sendPacket(c, msg); err != nil {
				return nil
			}
			if msg.Fatal {
				select {
				case <-controls:
				case <-ctx.Done():
				}
				return nil
			}
		}
	}
}

func main() {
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
	if home == "" {
		home = defaultHome
	}
	if !validHome(home) || relay(ctx, c, home) != nil {
		sendPacket(c, update{Error: "Pallida could not start. Check the installation and try again.", Fatal: true})
		for {
			if _, err := readPacket(c); err != nil {
				return
			}
		}
	}
}
