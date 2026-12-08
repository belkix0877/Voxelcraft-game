// Voxelcraft data: graphics presets. Plain data only (JSON-shaped) — no code.
// rd: view distance in chunks · resScale: render scale · hidpi: full | balanced | fast
VC.data('presets', {
  "low":    { "rd": 4,  "resScale": 0.8, "dynRes": true,  "hidpi": "fast",     "smooth": false, "ao": false, "leaves": "fast",  "clouds": "off",   "particles": "reduced", "mipmaps": false, "msaa": false, "wave": false, "water": false, "weather": true, "shadows": "off",   "post": false, "shading": "fast",  "tufts": false },
  "medium": { "rd": 6,  "resScale": 0.9, "dynRes": true,  "hidpi": "balanced", "smooth": true,  "ao": true,  "leaves": "fancy", "clouds": "fast",  "particles": "all",     "mipmaps": true,  "msaa": false, "wave": false, "water": true,  "weather": true, "shadows": "low",   "post": false, "shading": "fancy", "tufts": false },
  "high":   { "rd": 9,  "resScale": 1,   "dynRes": false, "hidpi": "balanced", "smooth": true,  "ao": true,  "leaves": "fancy", "clouds": "fancy", "particles": "all",     "mipmaps": true,  "msaa": false, "wave": true,  "water": true,  "weather": true, "shadows": "high",  "post": true,  "shading": "fancy", "tufts": true },
  "ultra":  { "rd": 12, "resScale": 1,   "dynRes": false, "hidpi": "full",     "smooth": true,  "ao": true,  "leaves": "fancy", "clouds": "fancy", "particles": "all",     "mipmaps": true,  "msaa": true,  "wave": true,  "water": true,  "weather": true, "shadows": "ultra", "post": true,  "shading": "fancy", "tufts": true }
});
