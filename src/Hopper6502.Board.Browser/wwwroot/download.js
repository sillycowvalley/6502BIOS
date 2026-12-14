// Why this file exists: only JavaScript can make a link with the download attribute and click
// it, which makes the browser save a file the site serves instead of opening it in a tab. The
// board page's downloads (BoardView, through PageDownload.cs) come here. Nobody needs to edit
// this file.

export function save(url, name) {
    const link = document.createElement('a');
    link.href = url;
    link.download = name;
    link.rel = 'noopener';
    document.body.appendChild(link);
    link.click();
    link.remove();
}
