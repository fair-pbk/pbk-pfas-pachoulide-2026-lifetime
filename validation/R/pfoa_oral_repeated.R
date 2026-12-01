# --------------------------------------------------------------------------- #
# Script for running the NG-PBK model with the actual TK parameters and estimating the toxicokinetics of PFAS
# This is not running in probabilistic, but only deterministic
# To run in probabilistic one can use the 95th and 5th quartiles of the TK parameters and the latin-hypercube design found in the file "Run_NG_PBK_model_with_QSPR_params_and_MC.R"
# Chrysanthi Pachoulide, September 2026
# --------------------------------------------------------------------------- #

rm(list=ls()) # to clear out the global environment


# Load packages
library(ggplot2)
library(deSolve)
library(tidyverse)
library(glue)
library(readxl)
#library(PKNCA)
library(parallel)
#library(pracma)
#library(viridis)
#library(lhs)
#library(data.table)
#library(patchwork)

# For plotting
library(showtext)
#font_add(family = "Garamond", regular = "GARA.TTF")
showtext_auto()

# Set output storage directory
model_id <- "pbk_pfoa_pachoulide_2026"
OUTPUT <- "validation/outputs/reference/oral_repeated"
if (!dir.exists(file.path(OUTPUT))) {
  dir.create(file.path(OUTPUT), recursive = TRUE)
}

# Select PFAS
PFAS_list <- c("PFOA")

# Define daily oral dose per kg bw
OD <- 0.00019 #14450*2203.137

nPFAS <- length(PFAS_list)

## Tissue constituents for partition coefficient calculation
Physio.data <- read_csv("validation/R/TissueComposition.csv") %>% 
  filter(Species == "Human") %>%
  filter(!Tissue %in% c("Comment", "NamingInUtsey")) %>%
  select(- c(Comment, Species)) %>% 
  mutate(across(-Tissue, as.numeric))

## Input parameters
Physio_params <- read_xlsx("validation/R/Physio_Parameters.xlsx") 
TK_params <- read_csv("validation/R/Final_TK_Parameters.csv") 

# load functions
source("validation/R/functions_NG_PBK_model.R")

PFAS_i <- PFAS_list[1]
message(glue("{PFAS_i}-n{1}-----------------------------------"))

# parameters
parm.phys <- Physio_params$Value
names(parm.phys) <- Physio_params$Abbreviation

names_parm.TK <- TK_params |> 
  filter(PFAS == PFAS_i) |> 
  select(Parameter) |> pull()

parm.TK <- TK_params |> 
  filter(PFAS == PFAS_i) |> 
  select(median) |> pull()

names(parm.TK) <- names_parm.TK
pars <- c(parm.phys, parm.TK)

Dose_ug_day <- OD*parm.phys[["BW"]]
TIMES <- seq(0, 365, by = 1)
ODevents <- data.frame(var = "AIL",
                       time = 0:365, # daily exposure
                       value = Dose_ug_day,
                       method = "add") 

A_init <- c(AIL = 0,
            AI = 0, 
            AFe = 0,
            AL_ec = 0,
            AL_ic = 0,
            APTT = 0,
            APTL = 0,
            ARKT = 0,
            ARKL = 0,
            AUr = 0,
            AA = 0,
            AR = 0,
            AP = 0,
            AMp = 0,
            InMB = 0)

PBK.out <- lsoda(y = A_init,
                 times = TIMES, 
                 func = PBK.model.f,
                 parms = pars,
                 events = list(data = ODevents),
                 rtol = 1e-4,        
                 atol = 1e-6,
                 hmax = 0.5,         
                 maxsteps = 100000)

PBK_OUTPUT <- as.data.frame(PBK.out) 
PBK_OUTPUT[,-1] <- pmax(PBK_OUTPUT[,-1], 0)
write.csv(PBK_OUTPUT, paste(OUTPUT, "/", model_id, ".csv", sep=""), row.names=FALSE)
