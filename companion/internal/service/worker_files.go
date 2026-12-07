package service

import (
	"context"
	"errors"
	"io/fs"
	"log"
	"os"
	"path/filepath"
	"time"
	"unsafe"

	"golang.org/x/sys/unix"
)

// Native source mutations replace directory scans. Access/open events are not
// watched: our own discovery and thumbnail reads must never wake another pass.
func (s *Service) watchWorkerSources(ctx context.Context) {
	delay := time.Second
	for ctx.Err() == nil {
		if err := s.workerFileEvents(ctx); err != nil && ctx.Err() == nil {
			log.Print("Worker filesystem notifications unavailable; check inotify capacity and source access: ", err)
		}
		if ctx.Err() != nil {
			return
		}
		wait(ctx, delay)
		delay = min(2*delay, 30*time.Second)
	}
}

type workerFileWatch struct {
	path, control string
	device, inode uint64
}

func (s *Service) workerFileEvents(ctx context.Context) error {
	fd, err := unix.InotifyInit1(unix.IN_CLOEXEC | unix.IN_NONBLOCK)
	if err != nil {
		return err
	}
	f := os.NewFile(uintptr(fd), "worker-events")
	defer f.Close()
	stop := context.AfterFunc(ctx, func() { f.Close() })
	defer stop()
	watches := map[int]workerFileWatch{}
	paths := map[string]int{}
	add := func(path, control string) error {
		var st unix.Stat_t
		if err := unix.Lstat(path, &st); err != nil {
			return err
		}
		if old, ok := paths[path]; ok {
			if v := watches[old]; v.device == uint64(st.Dev) && v.inode == st.Ino {
				return nil
			}
			delete(paths, path)
			delete(watches, old)
			_, _ = unix.InotifyRmWatch(fd, uint32(old))
		}
		if len(paths) >= 100000 {
			return unix.ENOSPC
		}
		mask := uint32(unix.IN_CLOSE_WRITE | unix.IN_CREATE | unix.IN_DELETE | unix.IN_MOVED_TO | unix.IN_MOVED_FROM | unix.IN_DELETE_SELF | unix.IN_MOVE_SELF | unix.IN_ONLYDIR | unix.IN_DONT_FOLLOW)
		if control != "" {
			mask |= unix.IN_ATTRIB
		}
		wd, err := unix.InotifyAddWatch(fd, path, mask)
		if err != nil {
			return err
		}
		paths[path] = wd
		if old, ok := watches[wd]; ok && old.path != path {
			delete(paths, old.path)
		}
		watches[wd] = workerFileWatch{path: path, control: control, device: uint64(st.Dev), inode: st.Ino}
		return nil
	}
	rescan := func() error {
		seen := map[string]bool{}
		for _, root := range s.config.Roots {
			err := filepath.WalkDir(root.Path, func(path string, entry fs.DirEntry, err error) error {
				if err != nil {
					return nil
				} // Locked/withheld locations are revisited on broker publication.
				if !entry.IsDir() {
					return nil
				}
				if path != root.Path && filesystemHidden(entry.Name()) {
					return filepath.SkipDir
				}
				if err := add(path, ""); err != nil {
					if errors.Is(err, unix.EACCES) || errors.Is(err, unix.ENOENT) {
						return filepath.SkipDir
					}
					return err
				}
				seen[path] = true
				return nil
			})
			if err != nil {
				return err
			}
		}
		for wd, v := range watches {
			if v.control == "" && !seen[v.path] {
				delete(paths, v.path)
				delete(watches, wd)
				_, _ = unix.InotifyRmWatch(fd, uint32(wd))
			}
		}
		return nil
	}
	if s.config.State != "" {
		if err := add(s.config.State, workNotice); err != nil {
			return err
		}
	}
	if s.config.ProtectedRuntime != "" {
		if err := add(s.config.ProtectedRuntime, "status.json"); err != nil {
			return err
		}
	}
	if s.config.ArchiveDrainFile != "" {
		if err := add(filepath.Dir(s.config.ArchiveDrainFile), filepath.Base(s.config.ArchiveDrainFile)); err != nil {
			return err
		}
	}
	if err := rescan(); err != nil {
		return err
	}
	// Startup/reconnect closes the race between installing watches and scanning
	// durable queues. It also catches changes while the event descriptor was down.
	s.events().notify()
	var buffer [64 * 1024]byte
	for ctx.Err() == nil {
		n, err := f.Read(buffer[:])
		if err != nil {
			return err
		}
		files, control, scan := false, false, false
		for offset := 0; offset+unix.SizeofInotifyEvent <= n; {
			e := (*unix.InotifyEvent)(unsafe.Pointer(&buffer[offset]))
			end := offset + unix.SizeofInotifyEvent + int(e.Len)
			if end > n {
				return unix.EINVAL
			}
			name := unix.ByteSliceToString(buffer[offset+unix.SizeofInotifyEvent : end])
			watch, known := watches[int(e.Wd)]
			if e.Mask&unix.IN_Q_OVERFLOW != 0 {
				files, control, scan = true, true, true
			} else if !known {
				offset = end
				continue
			} else if e.Mask&unix.IN_IGNORED != 0 {
				delete(paths, watch.path)
				delete(watches, int(e.Wd))
				scan = true
			} else if watch.control != "" {
				if name == watch.control {
					control = true
					if watch.control == "status.json" {
						scan = true
					}
				}
			} else if !filesystemHidden(name) {
				files = true
				if e.Mask&(unix.IN_ISDIR|unix.IN_UNMOUNT|unix.IN_DELETE_SELF|unix.IN_MOVE_SELF) != 0 {
					scan = true
				}
			}
			offset = end
		}
		if scan {
			if err := rescan(); err != nil {
				return err
			}
		}
		if control {
			s.events().notify()
		} else if files {
			s.events().notify(workDiscover, workThumbnails)
		}
	}
	return ctx.Err()
}
