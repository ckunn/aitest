import "./styles.css";

const IMAGE_EXTENSIONS = /\.(avif|bmp|gif|heic|heif|jpe?g|png|svg|webp)$/i;

const elements = {
  welcome: document.querySelector("#welcome"),
  player: document.querySelector("#player"),
  chooseFolder: document.querySelector("#choose-folder"),
  chooseFiles: document.querySelector("#choose-files"),
  dropZone: document.querySelector("#drop-zone"),
  folderInput: document.querySelector("#folder-input"),
  fileInput: document.querySelector("#file-input"),
  back: document.querySelector("#back-button"),
  photo: document.querySelector("#current-photo"),
  ambient: document.querySelector("#ambient"),
  stage: document.querySelector("#image-stage"),
  name: document.querySelector("#photo-name"),
  count: document.querySelector("#photo-count"),
  previous: document.querySelector("#previous-button"),
  next: document.querySelector("#next-button"),
  play: document.querySelector("#play-button"),
  fit: document.querySelector("#fit-button"),
  fullscreen: document.querySelector("#fullscreen-button"),
  interval: document.querySelector("#interval-select"),
  progress: document.querySelector("#progress"),
  toast: document.querySelector("#toast"),
};

const state = {
  photos: [],
  order: [],
  position: 0,
  isPlaying: true,
  intervalSeconds: Number(localStorage.getItem("liuguang-interval")) || 5,
  timer: null,
  cover: localStorage.getItem("liuguang-fit") === "cover",
  touchStartX: 0,
};

if ([3, 5, 8, 12, 20].includes(state.intervalSeconds)) {
  elements.interval.value = String(state.intervalSeconds);
}

function isImage(file) {
  return file.type.startsWith("image/") || IMAGE_EXTENSIONS.test(file.name);
}

function shuffledIndexes(length, avoidFirst = -1) {
  const indexes = Array.from({ length }, (_, index) => index);

  for (let index = indexes.length - 1; index > 0; index -= 1) {
    const swapWith = Math.floor(Math.random() * (index + 1));
    [indexes[index], indexes[swapWith]] = [indexes[swapWith], indexes[index]];
  }

  if (indexes.length > 1 && indexes[0] === avoidFirst) {
    [indexes[0], indexes[1]] = [indexes[1], indexes[0]];
  }

  return indexes;
}

function clearPhotos() {
  clearTimeout(state.timer);
  state.photos.forEach(({ url }) => URL.revokeObjectURL(url));
  state.photos = [];
  state.order = [];
  state.position = 0;
}

function showToast(message) {
  elements.toast.textContent = message;
  elements.toast.classList.add("visible");
  clearTimeout(showToast.timer);
  showToast.timer = setTimeout(() => elements.toast.classList.remove("visible"), 2400);
}

function loadFiles(fileList) {
  const files = Array.from(fileList).filter(isImage);

  if (!files.length) {
    showToast("没有找到可读取的照片");
    return;
  }

  clearPhotos();
  state.photos = files.map((file) => ({
    file,
    name: file.name,
    url: URL.createObjectURL(file),
  }));
  state.order = shuffledIndexes(state.photos.length);
  state.position = 0;
  state.isPlaying = true;

  elements.welcome.hidden = true;
  elements.player.hidden = false;
  elements.play.classList.remove("paused");
  elements.play.setAttribute("aria-label", "暂停");
  applyFit();
  renderPhoto(false);
  showToast(`已载入 ${files.length} 张照片`);
}

async function collectDirectoryFiles(directoryHandle) {
  const files = [];

  async function walk(handle) {
    for await (const entry of handle.values()) {
      if (entry.kind === "file") {
        const file = await entry.getFile();
        if (isImage(file)) files.push(file);
      } else if (entry.kind === "directory") {
        await walk(entry);
      }
    }
  }

  await walk(directoryHandle);
  return files;
}

async function chooseDirectory() {
  if (!("showDirectoryPicker" in window)) {
    elements.folderInput.click();
    return;
  }

  try {
    const handle = await window.showDirectoryPicker({ mode: "read" });
    const files = await collectDirectoryFiles(handle);
    loadFiles(files);
  } catch (error) {
    if (error.name !== "AbortError") {
      showToast("无法读取该文件夹，请重试");
    }
  }
}

function restartTimer() {
  clearTimeout(state.timer);
  elements.progress.classList.remove("running");
  void elements.progress.offsetWidth;

  if (!state.isPlaying || state.photos.length < 2) return;

  elements.progress.style.setProperty("--duration", `${state.intervalSeconds}s`);
  elements.progress.classList.add("running");
  state.timer = setTimeout(showNext, state.intervalSeconds * 1000);
}

function renderPhoto(animate = true) {
  const photo = state.photos[state.order[state.position]];
  if (!photo) return;

  const update = () => {
    elements.photo.src = photo.url;
    elements.photo.alt = photo.name;
    elements.name.textContent = photo.name.replace(/\.[^.]+$/, "");
    elements.count.textContent = `${state.position + 1} / ${state.photos.length}`;
    elements.ambient.style.backgroundImage = `url("${photo.url}")`;
    elements.photo.classList.remove("changing");
  };

  if (animate) {
    elements.photo.classList.add("changing");
    setTimeout(update, 220);
  } else {
    update();
  }

  restartTimer();
}

function showNext() {
  if (state.photos.length < 2) {
    restartTimer();
    return;
  }

  if (state.position === state.order.length - 1) {
    const currentIndex = state.order[state.position];
    state.order = shuffledIndexes(state.photos.length, currentIndex);
    state.position = 0;
  } else {
    state.position += 1;
  }

  renderPhoto();
}

function showPrevious() {
  if (state.photos.length < 2) return;
  state.position = (state.position - 1 + state.order.length) % state.order.length;
  renderPhoto();
}

function togglePlayback() {
  state.isPlaying = !state.isPlaying;
  elements.play.classList.toggle("paused", !state.isPlaying);
  elements.play.setAttribute("aria-label", state.isPlaying ? "暂停" : "播放");
  restartTimer();
}

function applyFit() {
  elements.stage.classList.toggle("cover", state.cover);
  elements.fit.title = state.cover ? "完整显示照片" : "让照片填满屏幕";
  elements.fit.setAttribute("aria-label", elements.fit.title);
}

function toggleFit() {
  state.cover = !state.cover;
  localStorage.setItem("liuguang-fit", state.cover ? "cover" : "contain");
  applyFit();
  showToast(state.cover ? "已切换为填满画面" : "已切换为完整显示");
}

async function toggleFullscreen() {
  try {
    if (!document.fullscreenElement) {
      await elements.player.requestFullscreen();
    } else {
      await document.exitFullscreen();
    }
  } catch {
    showToast("浏览器暂不支持全屏");
  }
}

function closePlayer() {
  clearTimeout(state.timer);
  state.isPlaying = false;
  elements.player.hidden = true;
  elements.welcome.hidden = false;
  if (document.fullscreenElement) document.exitFullscreen();
}

function handleKeyboard(event) {
  if (elements.player.hidden) return;
  const action = {
    ArrowLeft: showPrevious,
    ArrowRight: showNext,
    " ": togglePlayback,
    f: toggleFullscreen,
    F: toggleFullscreen,
  }[event.key];

  if (action) {
    event.preventDefault();
    action();
  }
}

elements.chooseFolder.addEventListener("click", chooseDirectory);
elements.chooseFiles.addEventListener("click", () => elements.fileInput.click());
elements.dropZone.addEventListener("click", chooseDirectory);
elements.folderInput.addEventListener("change", (event) => loadFiles(event.target.files));
elements.fileInput.addEventListener("change", (event) => loadFiles(event.target.files));
elements.back.addEventListener("click", closePlayer);
elements.previous.addEventListener("click", showPrevious);
elements.next.addEventListener("click", showNext);
elements.play.addEventListener("click", togglePlayback);
elements.fit.addEventListener("click", toggleFit);
elements.fullscreen.addEventListener("click", toggleFullscreen);
elements.interval.addEventListener("change", (event) => {
  state.intervalSeconds = Number(event.target.value);
  localStorage.setItem("liuguang-interval", String(state.intervalSeconds));
  restartTimer();
});

elements.dropZone.addEventListener("dragover", (event) => {
  event.preventDefault();
  elements.dropZone.classList.add("dragging");
});
elements.dropZone.addEventListener("dragleave", () => elements.dropZone.classList.remove("dragging"));
elements.dropZone.addEventListener("drop", (event) => {
  event.preventDefault();
  elements.dropZone.classList.remove("dragging");
  loadFiles(event.dataTransfer.files);
});

elements.stage.addEventListener("touchstart", (event) => {
  state.touchStartX = event.changedTouches[0].clientX;
}, { passive: true });
elements.stage.addEventListener("touchend", (event) => {
  const difference = event.changedTouches[0].clientX - state.touchStartX;
  if (Math.abs(difference) > 55) {
    if (difference > 0) showPrevious();
    else showNext();
  }
}, { passive: true });

document.addEventListener("keydown", handleKeyboard);
document.addEventListener("fullscreenchange", () => {
  const isFullscreen = Boolean(document.fullscreenElement);
  elements.fullscreen.setAttribute("aria-label", isFullscreen ? "退出全屏" : "进入全屏");
});
window.addEventListener("beforeunload", clearPhotos);
