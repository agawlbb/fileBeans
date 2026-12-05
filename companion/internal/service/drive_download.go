package service

import (
	"context"
	"encoding/hex"
	"errors"
	"io"
	"os"
	"path/filepath"
	"strings"
	"sync"
	"time"
)

const driveDownloadWorkers = 4

type driveDownloadProgress struct {
	name     string
	bytes    int64
	reused   bool
	complete bool
	err      error
}

// Only the coordinator updates the journal. Workers own separate files and use
// a fixed buffer each; neither payloads nor goroutines grow with the selection.
func (s *Service) copyDriveSelectionLocal(ctx context.Context, j *Job, root rootFS, staged string, files []File) error {
	tasks := make(chan File, len(files))
	for _, f := range files {
		if err := ctx.Err(); err != nil {
			return err
		}
		rel, err := filepath.Rel(strings.Split(f.To, "/")[0], f.To)
		if err != nil || rel == ".." || strings.HasPrefix(rel, "../") {
			return ErrUnsafe
		}
		to := filepath.Join(staged, rel)
		if err := safe(root, to); err != nil {
			return err
		}
		if f.Directory {
			if err := mkdir(root, to); err != nil {
				return err
			}
			j.ItemsDone++
		} else {
			if err := mkdir(root, filepath.Dir(to)); err != nil {
				return err
			}
			tasks <- f
		}
	}
	close(tasks)
	if err := s.checkpoint(j); err != nil {
		return err
	}
	workers := driveDownloadWorkers
	if s.config.Profile == "pi" {
		workers = 1
	}
	workers = min(workers, len(tasks))
	workCtx, cancel := context.WithCancel(ctx)
	defer cancel()
	events := make(chan driveDownloadProgress, driveDownloadWorkers*2)
	var wg sync.WaitGroup
	for range workers {
		wg.Add(1)
		go func() {
			defer wg.Done()
			for f := range tasks {
				if workCtx.Err() != nil {
					return
				}
				rel, _ := filepath.Rel(strings.Split(f.To, "/")[0], f.To)
				file, err := root.OpenFile(filepath.Join(staged, rel), os.O_CREATE|os.O_RDWR, 0600)
				if err == nil {
					err = s.streamDriveFile(workCtx, file, f, func(n int64, reused bool) error {
						select {
						case events <- driveDownloadProgress{name: f.To, bytes: n, reused: reused}:
							return nil
						case <-workCtx.Done():
							return workCtx.Err()
						}
					})
					closeErr := file.Close()
					if err == nil {
						err = closeErr
					}
				}
				events <- driveDownloadProgress{name: f.To, complete: err == nil, err: err}
				if err != nil {
					cancel()
					return
				}
			}
		}()
	}
	go func() { wg.Wait(); close(events) }()
	ticker := time.NewTicker(time.Second)
	defer ticker.Stop()
	last := time.Now()
	var transferred int64
	var failure error
	for {
		select {
		case event, ok := <-events:
			if !ok {
				if failure != nil {
					return failure
				}
				if err := ctx.Err(); err != nil {
					return err
				}
				return s.checkpoint(j)
			}
			j.Current = event.name
			j.Done += event.bytes
			if !event.reused {
				transferred += event.bytes
			}
			if event.complete {
				j.ItemsDone++
			}
			if event.err != nil {
				if failure == nil || errors.Is(failure, context.Canceled) {
					failure = event.err
				}
				cancel()
			}
		case now := <-ticker.C:
			if failure != nil {
				continue
			}
			j.Speed = float64(transferred) / now.Sub(last).Seconds()
			last, transferred = now, 0
			_, err := s.googleForConnection(peerDriveConnection(ctx))
			if err == nil {
				err = s.checkpoint(j)
			}
			if err != nil {
				failure = err
				cancel()
			}
		}
	}
}

// Resume from the actual staged length, hashing the prefix before appending.
// One HTTP body stays open for the rest of the file. Source metadata is checked
// at both ends, and the pinned content hash must match before publication.
func (s *Service) streamDriveFile(ctx context.Context, file *os.File, f File, progress func(int64, bool) error) error {
	h, expected, err := peerHasher(f.Hash)
	if err != nil {
		return err
	}
	st, err := file.Stat()
	if err != nil {
		return err
	}
	offset := st.Size()
	if offset > f.Size {
		return ErrConflict
	}
	if err = s.verifyPeerFile(ctx, f); err != nil {
		return err
	}
	if _, err = io.Copy(h, moveReader{ctx: ctx, reader: io.NewSectionReader(file, 0, offset)}); err != nil {
		return err
	}
	if err = progress(offset, true); err != nil {
		return err
	}
	if offset < f.Size {
		reader, err := s.driveContent(ctx, f.From, offset, peerDriveConnection(ctx))
		if err != nil {
			return err
		}
		defer reader.Close()
		buffer := make([]byte, 256<<10)
		for offset < f.Size {
			length := int(min(int64(len(buffer)), f.Size-offset))
			if err = ctx.Err(); err != nil {
				return err
			}
			if err = s.piPace(ctx, length); err != nil {
				return err
			}
			n, readErr := reader.Read(buffer[:length])
			if n > 0 {
				written, writeErr := file.WriteAt(buffer[:n], offset)
				if writeErr != nil {
					return writeErr
				}
				if written != n {
					return io.ErrShortWrite
				}
				h.Write(buffer[:n])
				offset += int64(n)
				if err = progress(int64(n), false); err != nil {
					return err
				}
			}
			if readErr != nil {
				if readErr == io.EOF && offset == f.Size {
					break
				}
				if readErr == io.EOF {
					return io.ErrUnexpectedEOF
				}
				return readErr
			}
			if n == 0 {
				return io.ErrNoProgress
			}
		}
	}
	if hex.EncodeToString(h.Sum(nil)) != expected {
		return ErrConflict
	}
	if err = s.verifyPeerFile(ctx, f); err != nil {
		return err
	}
	return file.Sync()
}
